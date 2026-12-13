# meus-dotfiles

Shell (zsh + oh-my-zsh + powerlevel10k) e `.vscode` de ROS 2 — **o mesmo** no host e em qualquer container.

> Recebeu um repositório/container novo do laboratório? Passo a passo em [`GUIA_NOVO_CONTAINER_LAB.md`](GUIA_NOVO_CONTAINER_LAB.md).

## Como fica em cada lugar

| Lugar | Como os dotfiles chegam lá | Precisa fazer algo? |
|---|---|---|
| **Host** (seu computador) | `~/.zshrc` curto que faz `source` do `zshrc` daqui | Não (já configurado) |
| **Container com `docker run`** (ex.: `robotics_ros_pedro_joao`) | O `run.sh` monta esta pasta em `~/meus-dotfiles` e roda o `install.sh` ao iniciar | Não |
| **Dev Container do VS Code** (projeto com `devcontainer.json`) | VS Code clona este repositório e roda o `install.sh` (configuração `dotfiles.*` do usuário) | Não, mas precisa de `git push` para ele ver as mudanças |
| **Container que veio pronto (ex.: do laboratório)** | No host, com o container rodando: `dotfiles_no_container <nome>` (TAB completa o nome) | Um comando por container novo |
| **Container qualquer, de dentro dele** | `git clone https://github.com/PedroBernardiJ1/meus-dotfiles.git ~/meus-dotfiles && ~/meus-dotfiles/install.sh && exec zsh` | Um comando |

Com a pasta **montada** (2ª linha), editar um arquivo aqui vale na hora dentro do container — não
precisa reconstruir imagem nem dar push.

Para levar para **outro projeto com Docker**, acrescente ao `docker run` dele:

```bash
-v ~/Repositórios/meus-dotfiles:/home/<usuario>/meus-dotfiles
```

e faça o container rodar `~/meus-dotfiles/install.sh` antes de abrir o zsh (veja o
`docker/scripts/run.sh` do `robotics_ros_pedro_joao`).

## Repositório que veio pronto (Dockerfile, run.sh e .vscode do laboratório)

Não precisa mexer em nada do repositório deles. Suba o container do jeito que o laboratório manda
e, no host:

```bash
dotfiles_no_container <nome_do_container>
```

O que acontece com as coisas do laboratório:

| Deles | O que os dotfiles fazem |
|---|---|
| `~/.bashrc` com `export`/`source` (ROS_DOMAIN_ID, RMW, workspace...) | O zsh não lê o `.bashrc`, então o `install.sh` **copia essas linhas** para o `~/.zshrc` (`setup.bash` vira `setup.zsh`) e mostra o que trouxe. Revise. |
| `~/.zshrc` próprio | Vira `~/.zshrc.bak.<data>`, e os `export`/`source` dele também são trazidos. |
| Prompt próprio (`PS1`, ex.: `(ROS_ID=82) user@host`) | Não é trazido (apagaria o p10k). O `ROS_DOMAIN_ID` aparece no p10k, à direita, como `ROS_ID=82`. |
| `ENV` no Dockerfile | Nada a fazer: vale em qualquer shell. |
| `.vscode` do workspace | **Intocado**: o `install.sh` não copia o seu modelo para um `.vscode` que não é seu. |
| Workspace sem o seu `ros.sh` | `build`, `buildpkg`, `bringup`, `ros2 run`... funcionam mesmo assim, chamando o colcon direto. |

É uma cópia (não um mount): para levar uma mudança feita no host, rode o comando de novo.

## Workspace ROS novo

Dentro do workspace (a pasta que tem `src/`), uma vez:

```bash
inject_vscode
```

Ele acha o workspace sozinho (mesmo se você estiver dentro de um pacote), copia o `.vscode` sem
sobrescrever nada e ajusta a distro e a versão do Python do container. Depois disso, `build`,
`buildpkg`, `bringup`, `ros2 run`... funcionam nesse workspace — os aliases usam o workspace da
pasta onde você está, então vários workspaces no mesmo container não atrapalham.

No VS Code, abra a pasta do workspace (a que tem o `.vscode`), não a raiz do repositório.
O `GUIA_DE_COMANDOS.md` copiado junto explica cada comando.

## O que cada coisa faz

| Arquivo | Função |
|---|---|
| `install.sh` | Instala o que faltar (zsh, e onde há ROS: gdb, jq, rosdep, colcon, argcomplete), oh-my-zsh, plugins e tema; cria o `~/.zshrc` curto e o link `~/.p10k.zsh`; copia o `.vscode` para o workspace. Pode rodar de novo sem problema, inclusive no host. |
| `zshrc` | A configuração do zsh. Detecta sozinho se está no host ou num container e se há ROS/conda. |
| `p10k.zsh` | Visual do prompt (Powerlevel10k). `~/.p10k.zsh` é um link para ele: `p10k configure` já salva aqui. |
| `zsh/ros.zsh` | Aliases de ROS (`build`, `buildpkg`, `bringup`, `refresh`, `ros2 run/launch`...). Carregado só onde existe `/opt/ros`. Usa o `.vscode/ros.sh` do workspace se existir; senão, o colcon direto. |
| `dotfiles-no-container.sh` | No host: `dotfiles_no_container <container>` copia esta pasta para um container já rodando e roda o `install.sh` lá (pacotes como root, sem precisar de sudo; zsh vira o shell padrão). |
| `inject-vscode.sh` | Copia `vscode/` para `<workspace>/.vscode`, sem sobrescrever nada que já exista. No terminal: `inject_vscode [pasta]`. |
| `vscode/` | Modelo do `.vscode`: `tasks.json` (Ctrl+Shift+B), `launch.json` (F5 com gdb/debugpy), `c_cpp_properties.json`, `settings.json`, `extensions.json`, scripts `ros.sh` / `ros-env.sh` / `gdb-ros.sh` e o guia. |

## Onde colocar cada configuração nova

| Tipo de configuração | Onde |
|---|---|
| Vale para o zsh de qualquer máquina | `zshrc` daqui |
| Só para um computador (alias de um projeto, caminho local) | O `~/.zshrc` curto daquela máquina, embaixo do `source` |
| VS Code, para qualquer projeto (tema, inlay hints, ErrorLens...) | Configurações de **usuário** do VS Code (Settings Sync leva para outros computadores; containers herdam) |
| VS Code, só para workspaces ROS | `vscode/settings.json` daqui (e rode `inject_vscode` nos workspaces) |
| VS Code, só para UM projeto (ex.: `extraPaths` de interfaces customizadas) | O `.vscode/settings.json` daquele workspace |

## Por que o `~/.zshrc` não é um link

Ferramentas editam o `~/.zshrc` sozinhas: `conda init` acrescenta linhas, o `uninstall.sh` do
way2go roda `sed -i` nele. Num link, o `sed -i` troca o link por um arquivo comum (o vínculo com
este repositório some sem aviso) e os acréscimos cairiam dentro do repositório. Com o arquivo curto,
elas mexem só nele.

## Por que o `.vscode` é copiado e não linkado

O workspace costuma ser um bind mount do host (um link apontaria para um caminho que só existe no
container), e o build/extensões escrevem dentro de `.vscode` (`compile_commands.json`, `settings.json`) —
com link, isso sujaria este repositório. Para atualizar um arquivo do workspace com a versão daqui:
apague o arquivo no workspace e rode `inject_vscode` de novo.
