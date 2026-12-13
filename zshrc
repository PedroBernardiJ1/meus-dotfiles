# zshrc — configuração COMPARTILHADA do zsh: a mesma no host e em qualquer container.
#
# O ~/.zshrc de cada máquina é só um arquivo curto que faz `source` deste aqui (o install.sh cria).
# Coisas que valem para UMA máquina só (aliases de um projeto, caminhos locais) vão nesse
# ~/.zshrc curto, embaixo do source, e não aqui.
#
# Tudo abaixo é protegido por "se existir": no host não há ROS, no container não há conda, e nenhum
# dos dois dá erro por isso.

# Enable Powerlevel10k instant prompt. Should stay close to the top of ~/.zshrc.
# Initialization code that may require console input (password prompts, [y/n]
# confirmations, etc.) must go above this block; everything else may go below.
if [[ -r "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh" ]]; then
  source "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh"
fi

# Pasta real deste repositório (%x = arquivo sendo lido agora; :A resolve links; :h = pasta).
# Funciona tanto com `source .../zshrc` quanto com ~/.zshrc sendo um link para cá.
typeset -g DOTFILES_DIR="${${(%):-%x}:A:h}"

# Dentro de um container? (Docker cria /.dockerenv; Podman cria /run/.containerenv)
if [[ -f /.dockerenv || -f /run/.containerenv ]]; then
  typeset -g DOTFILES_IN_CONTAINER=1
else
  typeset -g DOTFILES_IN_CONTAINER=0
fi

# ── Oh My Zsh ───────────────────────────────────────────────────────────────────────────────────
export ZSH="$HOME/.oh-my-zsh"
ZSH_THEME="powerlevel10k/powerlevel10k"

if (( DOTFILES_IN_CONTAINER )); then
  # Um container --rm nasce sempre da mesma imagem antiga: o oh-my-zsh ia perguntar "atualizar?"
  # em todo terminal novo, e a atualização se perderia ao sair. Para atualizar, reconstrua a imagem.
  zstyle ':omz:update' mode disabled
else
  zstyle ':omz:update' frequency 10
fi

ENABLE_CORRECTION="true"

# zsh-syntax-highlighting tem que ser o último da lista (documentação do plugin)
plugins=(git zsh-autosuggestions zsh-syntax-highlighting)

if [[ -f "$ZSH/oh-my-zsh.sh" ]]; then
  source "$ZSH/oh-my-zsh.sh"   # já roda o compinit (com cache)
else
  print -u2 "[zshrc] oh-my-zsh não instalado: rode $DOTFILES_DIR/install.sh"
  autoload -Uz compinit && compinit
fi

# ── Completion, teclas e histórico ──────────────────────────────────────────────────────────────
# Menu de complete no TAB
zstyle ':completion:*' menu select
# (compinit não é chamado aqui de novo: o oh-my-zsh.sh já faz isso lá em cima, com cache por dia.)

# Busca inteligente no histórico: digite o começo do comando e use ↑ / ↓
bindkey '^[[A' history-beginning-search-backward
bindkey '^[[B' history-beginning-search-forward

# Histórico limpo e expandido
HISTSIZE=50000
SAVEHIST=50000
setopt hist_ignore_all_dups # Apaga duplicados (ex: não salva 10 'clear' seguidos)
setopt hist_ignore_space    # Ignora comandos iniciados com espaço (útil para senhas)
setopt hist_reduce_blanks   # Remove espaços em branco extras dos comandos salvos
setopt append_history       # Injeta o texto no final do ficheiro existente
setopt inc_append_history   # Guarda imediatamente após cada comando (não espera pelo exit)
unsetopt hist_save_by_copy  # Proíbe o Zsh de criar ficheiros temporários (.new) — necessário
                            # porque no container o ~/.zsh_history é um arquivo montado do host

# ── PATH ────────────────────────────────────────────────────────────────────────────────────────
# -U = sem entradas repetidas (antes o ~/.local/bin entrava duas vezes, uma delas como "//home/...")
typeset -U path PATH
path=("$HOME/.local/bin" $path)

# ── Prompt ──────────────────────────────────────────────────────────────────────────────────────
# To customize prompt, run `p10k configure` or edit ~/.p10k.zsh.
[[ ! -f ~/.p10k.zsh ]] || source ~/.p10k.zsh

# Compatibilidade de autocompletar do Bash no Zsh (ros2, colcon e rosdep usam o do bash)
autoload -U bashcompinit
bashcompinit

# ── Ferramentas que só existem em algumas máquinas ──────────────────────────────────────────────
# No Ubuntu o "bat" se chama "batcat"
if (( $+commands[batcat] && ! $+commands[bat] )); then
  alias bat="batcat"
fi

# Conda: procura nos lugares de instalação mais comuns (antes o caminho era fixo em /home/pedro,
# o que quebrava em qualquer outro usuário/máquina).
for _conda_root in "$HOME/miniconda3" "$HOME/anaconda3" "$HOME/miniforge3"; do
  [[ -x "$_conda_root/bin/conda" ]] || continue
  __conda_setup="$("$_conda_root/bin/conda" 'shell.zsh' 'hook' 2>/dev/null)"
  if [[ $? -eq 0 ]]; then
    eval "$__conda_setup"
  elif [[ -f "$_conda_root/etc/profile.d/conda.sh" ]]; then
    . "$_conda_root/etc/profile.d/conda.sh"
  else
    path=("$_conda_root/bin" $path)
  fi
  unset __conda_setup

  # TAB depois de "conda activate" lista os ambientes
  _conda() {
    if [[ $words[2] == activate ]]; then
      local -a envs
      envs=(${(f)"$(conda env list 2>/dev/null | sed -e '1,2d' -e '/^#/d' | awk '{print $1}')"})
      compadd -a envs
    fi
  }
  compdef _conda conda
  break
done
unset _conda_root

# ── ROS 2 (só onde existe /opt/ros, ou seja, nos containers) ────────────────────────────────────
# Workspace padrão; os aliases do ros.zsh usam o workspace da pasta onde você está, e só caem neste
# quando você está fora de qualquer workspace.
export ROS_WS_DIR="${ROS_WS_DIR:-$HOME/ros_ws}"

if [[ -d /opt/ros ]]; then
  # As imagens oficiais já definem ROS_DISTRO; se não, usa a primeira distro instalada
  if [[ -z "$ROS_DISTRO" ]]; then
    _ros_distros=(/opt/ros/*(N/:t))
    export ROS_DISTRO="${_ros_distros[1]}"
    unset _ros_distros
  fi

  [[ -f "/opt/ros/$ROS_DISTRO/setup.zsh" ]] && source "/opt/ros/$ROS_DISTRO/setup.zsh"
  [[ -f "$ROS_WS_DIR/install/setup.zsh" ]] && source "$ROS_WS_DIR/install/setup.zsh"

  # Logs do ROS coloridos mesmo quando a saída não é um terminal (ex.: ros2 launch, tasks do VS Code)
  export RCUTILS_COLORIZED_OUTPUT=1

  # Autocomplete inteligente do colcon
  [[ -f /usr/share/colcon_argcomplete/hook/colcon-argcomplete.zsh ]] && \
    source /usr/share/colcon_argcomplete/hook/colcon-argcomplete.zsh

  # Autocomplete de ros2 / colcon / rosdep
  if (( $+commands[register-python-argcomplete] )); then
    eval "$(register-python-argcomplete ros2)"
    eval "$(register-python-argcomplete colcon)"
    eval "$(register-python-argcomplete rosdep)"
  fi

  # Aliases curtos (build, buildpkg, bringup, ros2 run/launch...)
  [[ -f "$DOTFILES_DIR/zsh/ros.zsh" ]] && source "$DOTFILES_DIR/zsh/ros.zsh"
fi

# Copia o modelo de .vscode para um workspace ROS (nunca sobrescreve nada que já exista).
# Uso: inject_vscode [pasta_do_workspace]   (sem argumento: o workspace onde você está; senão $ROS_WS_DIR)
inject_vscode() {
  bash "$DOTFILES_DIR/inject-vscode.sh" "$@"
}

# Só no host: leva estes dotfiles para um container já rodando (ex.: um que veio pronto do
# laboratório), sem mexer em nada do projeto. Uso: dotfiles_no_container <container> [usuario]
if (( ! DOTFILES_IN_CONTAINER && $+commands[docker] )); then
  dotfiles_no_container() {
    bash "$DOTFILES_DIR/dotfiles-no-container.sh" "$@"
  }
  # TAB completa com os nomes dos containers rodando
  _dotfiles_no_container() {
    local -a containers
    containers=(${(f)"$(docker ps --format '{{.Names}}' 2>/dev/null)"})
    _describe 'container' containers
  }
  compdef _dotfiles_no_container dotfiles_no_container
fi
