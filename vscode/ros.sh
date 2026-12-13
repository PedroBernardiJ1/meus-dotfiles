#!/usr/bin/env bash
# ros.sh — comandos ROS 2 / colcon usados pelas tasks do VS Code e pelos aliases do zsh.
# Uso:  bash .vscode/ros.sh <comando> [args...]
#
#   build [Debug|Release|RelWithDebInfo] [args do colcon]   compila e atualiza o compile_commands
#   test [args do colcon]                                   colcon test + test-result
#   merge                                                   junta build/*/compile_commands.json
#   pylance                                                 atualiza o autocomplete Python (extraPaths); o build já chama
#   rosdep                                                  instala as dependências de src/ (auto-inicializa no 1º uso)
#   run <pacote> <executável> [args]                        ros2 run
#   launch <pacote> <arquivo> [args]                        ros2 launch
#   clean                                                   apaga build/ install/ log/ (pede confirmação)
#
# Roda sempre em bash e a partir da raiz do workspace, de qualquer diretório.

set -o pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WS="$(cd "$HERE/.." && pwd)"
cd "$WS" || exit 1

CC_OUT=".vscode/compile_commands.json"

usage() { sed -n '2,13p' "${BASH_SOURCE[0]}"; }

# Junta os compile_commands de todos os pacotes. Só substitui o arquivo final se o jq der certo
# (o '>' direto no destino zerava o arquivo quando o jq falhava).
merge_cc() {
  if [ -z "$(find build -maxdepth 2 -name compile_commands.json -print -quit 2>/dev/null)" ]; then
    echo "[merge] nenhum compile_commands.json em build/ (workspace só com pacotes Python?)"
    return 0
  fi
  if ! command -v jq >/dev/null 2>&1; then
    echo "[merge] 'jq' não encontrado. Instale com: sudo apt install jq" >&2
    return 1
  fi
  local tmp="$CC_OUT.tmp"
  if find build -maxdepth 2 -name compile_commands.json -print0 \
      | xargs -0 -r jq -s 'add | unique_by(.file)' > "$tmp"; then
    mv "$tmp" "$CC_OUT"
    echo "[merge] $(jq length "$CC_OUT") arquivos em $CC_OUT"
  else
    rm -f "$tmp"
    echo "[merge] falhou; o $CC_OUT anterior foi preservado" >&2
    return 1
  fi
}

# Atualiza o "python.analysis.extraPaths" do .vscode/settings.json com o que existe AGORA no workspace.
# Por que: o código Python das interfaces (.msg/.srv/.action) só existe depois do build, dentro de
# install/<pacote>/lib/pythonX/site-packages — o Pylance não acha sozinho. Mantida na mão, essa lista
# sempre fica para trás (pacote novo, pacote renomeado) e o autocomplete das mensagens some.
# Só mexe no trecho entre as marcas ">>> gerado" e "<<< fim do gerado"; o resto do arquivo fica intocado.
pylance_paths() {
  local settings="$HERE/settings.json"
  [ -f "$settings" ] || { echo "[pylance] $settings não existe; pulei"; return 0; }
  command -v python3 >/dev/null 2>&1 || { echo "[pylance] python3 não encontrado; pulei" >&2; return 0; }
  python3 - "$settings" "$WS" "${ROS_DISTRO:-}" <<'PY'
import glob, json, os, re, sys

settings, ws, distro = sys.argv[1], sys.argv[2], sys.argv[3]
if not distro and os.path.isdir("/opt/ros"):
    distros = sorted(os.listdir("/opt/ros"))
    distro = distros[0] if distros else ""
pyver = "python%d.%d" % sys.version_info[:2]

paths = []
# 1. ROS base e os pacotes "vendor" do Gazebo (só os que existem nesta imagem)
if distro:
    base = "/opt/ros/" + distro
    if os.path.isdir(base + "/lib/" + pyver + "/site-packages"):
        paths.append(base + "/lib/" + pyver + "/site-packages")
    paths += sorted(glob.glob(base + "/opt/*/lib/python"))

# 2. Código Python que o build gerou/instalou (interfaces). Pacotes ament_python com --symlink-install
#    só deixam um .egg-link e links para src/ aqui: esses não entram (são achados pelo item 3).
n_install = 0
for sp in sorted(glob.glob(os.path.join(ws, "install", "*", "lib", "python3*", "site-packages"))):
    reais = [e for e in os.scandir(sp)
             if e.is_dir(follow_symlinks=False) and e.name != "__pycache__"
             and not e.name.endswith((".egg-info", ".dist-info"))]
    if reais:
        paths.append("${workspaceFolder}/" + os.path.relpath(sp, ws))
        n_install += 1

# 3. Pacotes ament_python de src/ (pasta com setup.py + package.xml): permite importar um pacote
#    Python seu a partir de outro pacote, já direto do código-fonte, sem precisar de build.
n_src = 0
for setup in sorted(glob.glob(os.path.join(ws, "src", "*", "setup.py")) +
                    glob.glob(os.path.join(ws, "src", "*", "*", "setup.py"))):
    d = os.path.dirname(setup)
    if os.path.isfile(os.path.join(d, "package.xml")):
        paths.append("${workspaceFolder}/" + os.path.relpath(d, ws))
        n_src += 1

INI = "// >>> gerado pelo .vscode/ros.sh a cada build (ou: bash .vscode/ros.sh pylance). Não edite entre as marcas."
FIM = "// <<< fim do gerado"

def gerado(dentro):   # as linhas entre as marcas (marcas incluídas), com a indentação dada
    linhas = [dentro + INI]
    linhas += [dentro + json.dumps(p, ensure_ascii=False) + ("," if i < len(paths) - 1 else "")
               for i, p in enumerate(paths)]
    return "\n".join(linhas + [dentro + FIM])

texto = open(settings, encoding="utf-8").read()
marcas = re.search(r'^([ \t]*)//[ \t]*>>> gerado[^\n]*\n.*?^[ \t]*//[ \t]*<<< fim do gerado[^\n]*',
                   texto, re.S | re.M)
chave = re.search(r'^([ \t]*)"python\.analysis\.extraPaths"\s*:\s*\[.*?\]', texto, re.S | re.M)

if marcas:    # caso normal: troca só o que está entre as marcas (caminhos seus fora delas ficam)
    novo = texto[:marcas.start()] + gerado(marcas.group(1)) + texto[marcas.end():]
elif chave:   # 1ª vez neste workspace: a lista antiga (feita na mão) vira a lista gerada
    ind = chave.group(1)
    novo = (texto[:chave.start()] + ind + '"python.analysis.extraPaths": [\n'
            + gerado(ind + "  ") + "\n" + ind + "]" + texto[chave.end():])
else:         # chave ainda não existe: entra logo depois do "{" inicial
    i = texto.index("{") + 1
    novo = (texto[:i] + '\n  "python.analysis.extraPaths": [\n' + gerado("    ") + "\n  ],"
            + texto[i:])

if novo == texto:
    print("[pylance] extraPaths já estava em dia (%d caminhos)" % len(paths))
else:
    tmp = settings + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(novo)
    os.replace(tmp, settings)
    print("[pylance] extraPaths atualizado: %d do install/ (interfaces), %d pacotes Python de src/, %d do ROS"
          % (n_install, n_src, len(paths) - n_install - n_src))
PY
}

build() {
  local type="${1:-Debug}"
  [ $# -gt 0 ] && shift
  # shellcheck disable=SC1091
  . "$HERE/ros-env.sh" underlay
  # Opções extras (--packages-select ...) vão ANTES de --cmake-args, que consome o que vier depois.
  colcon build --symlink-install --event-handlers console_direct+ "$@" \
    --cmake-args "-DCMAKE_BUILD_TYPE=$type" -DCMAKE_EXPORT_COMPILE_COMMANDS=ON
  local rc=$?
  merge_cc
  local mrc=$?
  # mesmo se o build falhar em um pacote, os outros já instalados ganham autocomplete
  pylance_paths || true
  [ "$rc" -ne 0 ] && return "$rc"
  return "$mrc"
}

run_tests() {
  # shellcheck disable=SC1091
  . "$HERE/ros-env.sh" full
  colcon test --event-handlers console_direct+ "$@"
  colcon test-result --verbose
}

rosdep_install() {
  # shellcheck disable=SC1091
  . "$HERE/ros-env.sh" underlay
  # 1ª vez neste container (ou após rebuild da imagem): ainda não existe o índice do rosdep.
  # 'sudo rosdep init' é idempotente: se o Dockerfile já rodou isso no build, aqui só dá
  # "already exists" e o '|| true' ignora; se você esqueceu, ele resolve sozinho, sem travar.
  if [ ! -d "$HOME/.ros/rosdep/sources.cache" ]; then
    echo "[rosdep] cache não encontrado, inicializando (só acontece uma vez por container)..."
    # como root (container sem sudo) roda direto; senão usa sudo
    if [ "$(id -u)" -eq 0 ]; then rosdep init 2>/dev/null || true; else sudo rosdep init 2>/dev/null || true; fi
    rosdep update --rosdistro "$ROS_DISTRO"
  fi
  rosdep install --from-paths src --ignore-src -r -y --rosdistro "$ROS_DISTRO"
}

clean() {
  printf 'Apagar build/ install/ log/ em %s? [s/N] ' "$WS"
  read -r ans
  case "$ans" in
    s|S|y|Y) rm -rf build install log && echo "Limpo." ;;
    *) echo "Cancelado."; return 1 ;;
  esac
}

cmd="${1:-help}"
[ $# -gt 0 ] && shift
case "$cmd" in
  build)  build "$@" ;;
  test)   run_tests "$@" ;;
  merge)  merge_cc ;;
  pylance) pylance_paths ;;
  rosdep) rosdep_install ;;
  clean)  clean ;;
  run)    # shellcheck disable=SC1091
          . "$HERE/ros-env.sh" full; exec ros2 run "$@" ;;
  launch) # shellcheck disable=SC1091
          . "$HERE/ros-env.sh" full; exec ros2 launch "$@" ;;
  help|-h|--help) usage ;;
  *) echo "Comando desconhecido: $cmd" >&2; usage; exit 1 ;;
esac
