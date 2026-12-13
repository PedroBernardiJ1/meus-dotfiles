# Guia: recebi um repositório/container novo do Laboratório

Passo a passo para trabalhar num projeto que já vem pronto (Dockerfile, `run.sh`, `.vscode`)
com o **meu** zsh, p10k, aliases de ROS e extensões, **sem mexer em nada do repositório deles**.

> Detalhes de cada peça: `~/Repositórios/meus-dotfiles/README.md`.
> Comandos de ROS do dia a dia (build, run, debug): `GUIA_DE_COMANDOS.md` dentro de qualquer `.vscode` meu.

---

## Resumo rápido

| # | Onde | O que fazer |
|---|---|---|
| 1 | Host | Clonar o repositório e subir o container **do jeito que o Lab manda** |
| 2 | Host | `dotfiles_no_container <container>` |
| 3 | VS Code | *Attach to Running Container* e abrir a pasta do workspace |
| 4 | VS Code | Instalar as extensões (só na 1ª vez de cada imagem) |
| 5 | Container | Conferir ambiente e rodar `build` |
| 6 | Host | `git status` no repositório: tem que estar limpo |

---

## 1. Subir o container (host)

```bash
cd ~/Repositórios
git clone <url-do-repositorio-do-lab>
cd <repositorio>
# siga o README deles: normalmente algo como
./docker/scripts/build.sh     # constrói a imagem (1ª vez)
./docker/scripts/run.sh       # sobe o container
```

Não edite Dockerfile, `run.sh` nem `.vscode` deles para isso funcionar.

## 2. Levar meus dotfiles para dentro (host)

Num **terminal do host** (outra aba), com o container rodando:

```bash
docker ps                          # descobre o nome do container
dotfiles_no_container <nome>       # TAB completa o nome
# usuário diferente do padrão do container?  dotfiles_no_container <nome> <usuario>
```

O que ele faz:

- copia `~/Repositórios/meus-dotfiles` para `~/meus-dotfiles` no container (se o Lab já montar essa
  pasta, ele percebe e não copia);
- instala zsh, oh-my-zsh, p10k, plugins e, se houver ROS, `gdb`, `jq`, `rosdep`, `colcon`, argcomplete
  (como root, não precisa de senha de sudo);
- cria o `~/.zshrc` curto e **traz os `export`/`source` do `.bashrc` do Lab** (`ROS_DOMAIN_ID`,
  RMW, `setup.bash` → `setup.zsh`...) — ele mostra a lista do que trouxe: **leia**;
- deixa o zsh como shell padrão do usuário;
- **não** toca no `.vscode` deles.

> ⚠️ **Container recriado = rodar de novo.** Se o `run.sh` deles usa `--rm` (o container some ao
> fechar), tudo que foi instalado some junto. Cada vez que subir um container novo, repita o passo 2
> (leva uns 20 s). Mudou algo no `meus-dotfiles` no host? Também rode de novo para levar a mudança.

## 3. Abrir no VS Code

1. `Ctrl+Shift+P` → **Dev Containers: Attach to Running Container...** → escolha o container.
2. **File → Open Folder** → a pasta do **workspace** (a que tem `src/`; normalmente onde está o
   `.vscode` deles), não a raiz do repositório.
3. Abra um terminal (`Ctrl+'`): deve abrir no **zsh com o p10k** (ícones certos graças à fonte
   `MesloLGS NF`, já configurada no VS Code do host). Se abrir em bash, feche e abra o terminal de
   novo, ou rode `zsh`.

Se o projeto tiver `.devcontainer/devcontainer.json`, use **Reopen in Container** em vez do Attach:
aí o VS Code clona e instala meus dotfiles sozinho (passo 2 dispensado).

## 4. Extensões (só na 1ª vez de cada imagem)

- O VS Code oferece as recomendações do `extensions.json` deles → **Install All**.
- Faltando alguma minha? Na aba Extensões, cada extensão do host tem o botão
  **Install in Container**. As que eu mais uso em ROS: Python, Pylance, C/C++, CMake Tools,
  RDE ROS 2, XML/YAML (Red Hat), Flake8, ErrorLens, GitLens, Git Graph.
- **Fica salvo:** o VS Code anota as extensões instaladas por **imagem**
  (`~/.config/Code/User/globalStorage/ms-vscode-remote.remote-containers/imageConfigs/`). Nos próximos
  containers da mesma imagem elas voltam sozinhas (baixando de novo, ~1 min). ErrorLens, GitLens e
  Git Graph também estão em `dev.containers.defaultExtensions` nas minhas configurações de usuário
  (garantido em Dev Containers; no Attach, a lista por imagem é que vale).
- Quer que nem baixe de novo? Precisaria montar uma pasta do host em `~/.vscode-server` no `run.sh`
  deles (como no `robotics_ros`: `-v ~/.vscode-server-<projeto>:/home/<usuario>/.vscode-server`).
  Só faça se puder mexer no `run.sh` deles.

## 5. Conferir e compilar (terminal do container)

```bash
echo $ROS_DISTRO $ROS_DOMAIN_ID     # distro e domínio do Lab (o domínio também aparece no p10k: ROS_ID=xx)
cd <workspace>                      # a pasta com src/
installdeps                         # rosdep das dependências (se o Lab não fez na imagem)
build                               # colcon build do workspace todo
buildpkg <pacote>                   # só um pacote
ros2 run <pacote> <executavel>      # meu wrapper já faz o source do install/ antes
```

Os aliases (`build`, `buildpkg`, `bringup`, `refresh`, `clean_auto`, `ros2 run/launch`) funcionam
**mesmo sem o meu `ros.sh`**: sem ele, chamam o colcon direto (aparece um aviso uma vez por workspace).

## 6. Conferir que não sujei o repositório deles (host)

```bash
cd ~/Repositórios/<repositorio> && git status
```

Tem que mostrar só o que **eu** mudei no código. `build/`, `install/`, `log/` normalmente já estão no
`.gitignore` deles; se aparecerem, **não** faça commit deles.

---

## Situações especiais

| Situação | O que fazer |
|---|---|
| O repositório **não** traz `.vscode` | Dentro do workspace: `inject_vscode` → ganho meu `.vscode` completo (Ctrl+Shift+B, F5 com gdb, autocomplete de interfaces). Antes de commitar, veja se o Lab quer isso no repo (ou ponha `.vscode/` no `.gitignore`). |
| Traz `.vscode` deles, mas falta autocomplete de mensagens/serviços customizados (`from meu_pkg.msg import X` sublinhado) | Depois de um `build`, acrescente no `.vscode/settings.json` deles, em `python.analysis.extraPaths`, o caminho `${workspaceFolder}/install/<pacote_de_interfaces>/lib/python3.12/site-packages`. Isso muda um arquivo deles: confira o `git status` (se o `.vscode` for versionado, combine com o Lab antes). |
| Imports do ROS sublinhados / IntelliSense de C++ sem achar headers | Rode `build` uma vez (gera `install/` e `compile_commands.json`) e depois `Ctrl+Shift+P` → **Developer: Reload Window**. |
| Terminal com quadradinhos no lugar dos ícones | No **host**: VS Code → configuração `terminal.integrated.fontFamily` tem que ser `MesloLGS NF` (já está). Em outro computador: instalar a fonte MesloLGS NF lá. |
| Prompt do Lab aparecendo em vez do p10k | Não deveria (o `install.sh` filtra `PS1`). Se acontecer: `cat ~/.zshrc` no container e apague a linha do prompt embaixo do `source`. |
| Precisa de algo do `.bashrc` deles que não veio | Copie a linha para o `~/.zshrc` do container, **embaixo** do `source` (lá é o lugar das coisas daquela máquina). |
| Quero testar algo no bash do Lab, como eles usam | `bash` no terminal (o `.bashrc` deles continua intacto). |
| Algo deu errado na instalação | O erro aparece no próprio terminal do host (a saída de cada etapa só é mostrada quando ela falha). Corrigido o motivo, pode rodar `dotfiles_no_container <nome>` de novo sem problema. |
| GUI (RViz, Gazebo) não abre | É configuração do `run.sh` deles (X11/`DISPLAY`), não dos dotfiles. No host, às vezes resolve: `xhost +local:docker`. |

## O que fica **no host** e vale para tudo

| Coisa | Onde |
|---|---|
| zsh, p10k, aliases | `~/Repositórios/meus-dotfiles` (Git: `PedroBernardiJ1/meus-dotfiles`) |
| Fonte do terminal, IA, autofetch, extensões padrão de container | Configurações de usuário do VS Code (sincronizadas pelo Settings Sync) |
| Lista de extensões por imagem | `~/.config/Code/User/globalStorage/ms-vscode-remote.remote-containers/imageConfigs/` |

Mudou algo no `meus-dotfiles`? `git add`, `commit` e `push` nele — os Dev Containers clonam do GitHub,
e o `dotfiles_no_container` copia a versão do host.
