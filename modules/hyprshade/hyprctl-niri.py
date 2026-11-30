"""Faux `hyprctl` pour hyprshade sous niri.

hyprshade ne parle au compositeur qu'à travers deux commandes hyprctl :

    hyprctl eval "hl.config({ decoration = { screen_shader = '<chemin>' } })"
    hyprctl -j getoption decoration.screen_shader

Ce script les traduit pour niri (patché, cf. niri-screen-shader.patch) : le shader
est écrit dans ~/.config/niri/hyprshade.kdl (`screen-shader r#"<source GLSL>"#`),
fichier inclus par config.kdl et rechargé à chaud par niri. Le chemin du shader
actif est gardé en commentaire dans ce même fichier, seule source de vérité.

Le shader est validé avec glslangValidator avant d'être envoyé à niri, pour que
`hyprshade on` échoue avec un message clair plutôt qu'en silence.
"""

import json
import os
import re
import subprocess
import sys
import tempfile

EMPTY = "[[EMPTY]]"
GLSLANG = "@glslang@"
PATH_PREFIX = "// hyprshade-path: "


def kdl_path():
    config_home = os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")
    return os.path.join(config_home, "niri", "hyprshade.kdl")


def die(message):
    print(f"hyprctl (niri): {message}", file=sys.stderr)
    sys.exit(1)


def lua_unescape(s):
    return re.sub(r"\\(.)", r"\1", s)


def raw_string(src):
    """Chaîne brute KDL r#"..."# avec assez de # pour contenir la source."""
    hashes = "#"
    while '"' + hashes in src:
        hashes += "#"
    return f'r{hashes}"{src}"{hashes}'


def hoist_version(src):
    """Remonte la ligne #version en tête, comme le fait niri.

    GLSL ES exige #version avant tout, commentaires compris, alors que les
    shaders hyprshade/Hyprland commencent souvent par un commentaire. Les lignes
    après #version gardent leur numéro (messages d'erreur exacts).
    """
    lines = src.splitlines()
    for i, line in enumerate(lines):
        if line.lstrip().startswith("#version"):
            if i > 0:
                lines = [line.lstrip()] + lines[:i] + lines[i + 1:]
            return "\n".join(lines) + "\n"
    return src


def validate(path, src):
    # Sans #version, GLSL ES 1.00 est implicite mais glslang supposerait du GLSL
    # desktop : on ne valide que les shaders qui déclarent leur version.
    if not re.search(r"^\s*#version", src, re.MULTILINE):
        return
    # glslang déduit l'étage de l'extension : on passe par un .frag temporaire.
    with tempfile.NamedTemporaryFile("w", suffix=".frag") as tmp:
        tmp.write(hoist_version(src))
        tmp.flush()
        res = subprocess.run(
            [GLSLANG, tmp.name], capture_output=True, encoding="utf-8"
        )
    if res.returncode != 0:
        log = (res.stdout + res.stderr).replace(tmp.name, path).strip()
        die(f"shader invalide ({path}) :\n{log}")


def write_kdl(shader_path, src):
    if src is None:
        body = 'screen-shader ""\n'
    else:
        body = f"screen-shader {raw_string(src)}\n"
    content = (
        "// Généré par hyprshade (pont hyprctl -> niri, modules/hyprshade), ne pas éditer.\n"
        f"{PATH_PREFIX}{shader_path}\n"
        f"{body}"
    )

    dest = kdl_path()
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    # Écriture atomique : niri ne doit jamais lire un fichier à moitié écrit.
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(dest), prefix=".hyprshade-")
    with os.fdopen(fd, "w") as f:
        f.write(content)
    os.replace(tmp, dest)


def current_path():
    try:
        with open(kdl_path(), encoding="utf-8") as f:
            for line in f:
                if line.startswith(PATH_PREFIX):
                    return line[len(PATH_PREFIX):].rstrip("\n") or EMPTY
    except FileNotFoundError:
        pass
    return EMPTY


def cmd_eval(expr):
    m = re.search(r"screen_shader\s*=\s*'((?:[^'\\]|\\.)*)'", expr)
    if not m:
        die(f"seul decoration.screen_shader est pris en charge, reçu : {expr}")
    shader_path = lua_unescape(m.group(1))

    if shader_path == EMPTY:
        write_kdl(EMPTY, None)
        return

    try:
        with open(shader_path, encoding="utf-8") as f:
            src = f.read()
    except OSError as e:
        die(f"impossible de lire le shader : {e}")
    validate(shader_path, src)
    write_kdl(shader_path, src)


def cmd_getoption(option):
    if option.replace(":", ".") != "decoration.screen_shader":
        die(f"option non prise en charge : {option}")
    print(json.dumps({"option": "decoration:screen_shader", "str": current_path(), "set": True}))


def main(argv):
    args = [a for a in argv if a not in ("-j", "--json")]
    if len(args) == 2 and args[0] == "eval":
        cmd_eval(args[1])
    elif len(args) == 2 and args[0] == "getoption":
        cmd_getoption(args[1])
    else:
        die(f"commande non prise en charge sous niri : hyprctl {' '.join(argv)}")


if __name__ == "__main__":
    main(sys.argv[1:])
