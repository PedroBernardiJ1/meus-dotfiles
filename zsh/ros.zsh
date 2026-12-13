# ros.zsh — aliases curtos de ROS 2 (build, buildpkg, bringup, ros2 run/launch...). Sourceado pelo
# zshrc deste repositório de dotfiles (só onde existe /opt/ros). Mora em zsh/ e não em vscode/ porque
# NÃO é copiado para o workspace: uma cópia por workspace fazia as versões ficarem diferentes.
# Não sourceia ROS/colcon/argcomplete aqui: o zshrc já faz isso antes deste arquivo ser carregado.
#
# Funciona em dois tipos de workspace:
#   - com .vscode/ros.sh (o seu, depois do inject_vscode): tudo passa pelo ros.sh, igual às tasks do VS Code;
#   - sem ele (ex.: workspace que veio pronto do laboratório, com o .vscode deles): os mesmos aliases
#     chamam o colcon/ros2 direto, sem mexer em nada do workspace.
#
# Obs.: as tasks e o debug do VS Code NÃO usam este arquivo (rodam em bash via ros.sh) — editar ou
# apagar este arquivo não muda o comportamento de Ctrl+Shift+B / F5.

# Esta pasta é a raiz de um workspace? Sim se tiver .vscode/ros.sh, ou se for um workspace colcon:
# tem src/ com algum package.xml dentro, e não está ela mesma dentro de um src/ (pacotes C++ também
# têm uma pasta src/, mas de código, sem package.xml).
_ros_eh_ws() {
  [[ -f "$1/.vscode/ros.sh" ]] && return 0
  [[ -d "$1/src" && "${1:h:t}" != src ]] || return 1
  local -a pkgs
  pkgs=("$1"/src/*/package.xml(N) "$1"/src/*/*/package.xml(N))
  (( ${#pkgs} > 0 ))
}

# Acha o workspace em que você está: sobe a partir da pasta atual até achar um. Fora de qualquer
# workspace, tenta $ROS_WS_DIR (padrão ~/ros_ws). Assim os aliases funcionam em QUALQUER workspace.
_ros_ws() {
  local d="$PWD" padrao="${ROS_WS_DIR:-$HOME/ros_ws}"
  while [[ "$d" != "/" ]]; do
    _ros_eh_ws "$d" && { print -r -- "$d"; return 0; }
    d="${d:h}"
  done
  _ros_eh_ws "$padrao" && { print -r -- "$padrao"; return 0; }
  return 1
}

# Chama o ros.sh do workspace atual, ou o colcon direto se o workspace não tiver ros.sh.
# Todos os aliases abaixo passam por aqui.
_ros_sh() {
  local ws
  ws="$(_ros_ws)" || { print -u2 "[ros] nenhum workspace ROS aqui (pasta com src/<pacote>/package.xml)"; return 1; }
  if [[ -f "$ws/.vscode/ros.sh" ]]; then
    bash "$ws/.vscode/ros.sh" "$@"
  else
    _ros_colcon "$ws" "$@"
  fi
}

# Mesmos comandos do ros.sh, feitos direto no zsh. Roda tudo em subshell ( ... ): o ambiente que o
# comando carrega não vaza para o seu terminal.
typeset -gA _ROS_AVISADO
_ros_colcon() {
  local ws="$1" cmd="$2"
  shift 2
  if [[ -z "${_ROS_AVISADO[$ws]}" ]]; then
    print -u2 "[ros] $ws não tem .vscode/ros.sh: usando colcon/ros2 direto (para ter tasks e F5 meus aqui: inject_vscode)"
    _ROS_AVISADO[$ws]=1
  fi
  case "$cmd" in
    build)
      local tipo="${1:-Debug}"
      (( $# )) && shift
      (
        cd "$ws" || exit 1
        # Compila só com o ROS base carregado: com o install/ do próprio workspace no ambiente,
        # o colcon mistura versões dos pacotes (mesmo cuidado que o ros-env.sh tem).
        unset AMENT_PREFIX_PATH CMAKE_PREFIX_PATH COLCON_PREFIX_PATH AMENT_CURRENT_PREFIX
        source "/opt/ros/$ROS_DISTRO/setup.zsh"
        # Opções extras (--packages-select ...) vão ANTES de --cmake-args, que consome o que vier depois.
        colcon build --symlink-install --event-handlers console_direct+ "$@" \
          --cmake-args "-DCMAKE_BUILD_TYPE=$tipo" -DCMAKE_EXPORT_COMPILE_COMMANDS=ON
      ) ;;
    test)
      (
        cd "$ws" || exit 1
        [[ -f install/setup.zsh ]] && source install/setup.zsh
        colcon test --event-handlers console_direct+ "$@"
        colcon test-result --verbose
      ) ;;
    rosdep)
      ( cd "$ws" && rosdep install --from-paths src --ignore-src -r -y --rosdistro "$ROS_DISTRO" ) ;;
    clean)
      local ans
      read -r "ans?Apagar build/ install/ log/ em $ws? [s/N] "
      [[ "$ans" == [sSyY] ]] || { print "Cancelado."; return 1; }
      ( cd "$ws" && rm -rf build install log && print "Limpo." ) ;;
    run|launch)
      # sempre com o install/ fresquinho, sem precisar de refresh
      (
        [[ -f "$ws/install/setup.zsh" ]] && source "$ws/install/setup.zsh"
        command ros2 "$cmd" "$@"
      ) ;;
    *)
      print -u2 "[ros] comando desconhecido: $cmd"
      return 1 ;;
  esac
}

alias build="_ros_sh build Debug"               # compila em Debug (símbolos pro gdb) + gera compile_commands.json
alias buildrelease="_ros_sh build Release"      # compila otimizado, sem símbolos — não dá pra usar com F5 depois
alias runtests="_ros_sh test"                   # roda os testes (colcon test) e mostra o resultado
alias installdeps="_ros_sh rosdep"              # instala as dependências que faltam, lendo os package.xml de src/
alias clean_auto="_ros_sh clean"                # apaga build/install/log (pede confirmação antes)
alias bringup="_ros_sh launch"                  # uso: bringup meu_pacote arquivo.launch.py [args]
buildpkg() { _ros_sh build Debug --packages-select "$@"; }   # compila só os pacotes selecionados em Debug — uso: buildpkg nome_do_pacote1 nome_do_pacote2

# Recarrega o ambiente NESTE terminal — só precisa se rodar "ros2 run" direto, sem passar pelo build/buildpkg.
# (função e não alias porque o "source" precisa rodar no shell atual)
refresh() {
  local ws
  ws="$(_ros_ws)" || { print -u2 "[ros] nenhum workspace ROS aqui"; return 1; }
  [[ -f "$ws/install/local_setup.zsh" ]] || { print -u2 "[ros] $ws ainda não foi compilado (rode build)"; return 1; }
  source "$ws/install/local_setup.zsh"
}

# "ros2 run" e "ros2 launch" continuam com a sintaxe de sempre — só passam pelo _ros_sh por baixo,
# pra sempre carregar o install/ fresquinho do workspace. Qualquer outro subcomando (topic, node,
# param, bag...) vai direto pro ros2 de verdade, sem interferência. "command" abaixo é o jeito de
# dizer "ignore essa função, ache o programa de verdade" — evita a função chamar ela mesma.
ros2() {
  case "$1" in
    run|launch)
      if _ros_ws >/dev/null 2>&1; then _ros_sh "$@"; else command ros2 "$@"; fi ;;
    *) command ros2 "$@" ;;
  esac
}
