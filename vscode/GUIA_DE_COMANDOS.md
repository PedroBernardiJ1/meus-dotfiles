# Comandos do workspace `ros_ws` — referência

Guia de tudo que existe em `.vscode/` e nos aliases do terminal: o quê, quando usar, e o comando
"de verdade" por trás de cada um. (Vem do modelo em `meus-dotfiles/vscode/`, copiado pelo `inject_vscode`.)

## Como as camadas se encaixam

```
colcon / ros2 / rosdep     <- as ferramentas ROS de sempre
        ↑
   .vscode/ros.sh          <- script que chama a linha de cima com as flags certas
        ↑                     e o ambiente (ROS + workspace) já carregado
   aliases do ros.zsh      <- atalhos de terminal pro ros.sh (build, bringup, ros2 run...)
        ↑
  tasks.json / F5          <- botões do VS Code que chamam o ros.sh direto
```

Nada nas camadas de cima "esconde" nada: cada alias é uma linha de texto que expande pro comando
de baixo. Se algum dia um alias sumir ou você esquecer o que ele faz, `alias nome_do_alias` no
terminal mostra exatamente o que ele roda.

## Referência rápida

| Comando | Faz o quê | Quando usar | Manual (sem alias) |
|---|---|---|---|
| `build` | Compila tudo em Debug + atualiza autocomplete | Toda vez que mexer em código | `colcon build --symlink-install --cmake-args -DCMAKE_BUILD_TYPE=Debug -DCMAKE_EXPORT_COMPILE_COMMANDS=ON` |
| `buildpkg <pacote...>` | Compila só os pacotes listados, em Debug | Quando só mexeu num pacote — mais rápido | `colcon build --symlink-install --packages-select <pacote> --cmake-args -DCMAKE_BUILD_TYPE=Debug -DCMAKE_EXPORT_COMPILE_COMMANDS=ON` |
| `buildrelease` | Compila tudo otimizado, sem símbolos de debug | Medir performance de verdade / preparar pro robô | `colcon build --symlink-install --cmake-args -DCMAKE_BUILD_TYPE=Release -DCMAKE_EXPORT_COMPILE_COMMANDS=ON` |
| `ros2 run <pkg> <exe> [args]` | Roda um nó | Testar manualmente | `source install/setup.zsh && ros2 run <pkg> <exe>` |
| `bringup <pkg> <arquivo> [args]` | Roda um launch file | Subir vários nós de uma vez | `source install/setup.zsh && ros2 launch <pkg> <arquivo>` |
| `F5` (no VS Code) | Roda com breakpoint | Inspecionar variável / parar a execução | — |
| `runtests [--packages-select pkg]` | Roda os testes automáticos | Opcional, se ainda não escreveu teste nenhum | `colcon test && colcon test-result --verbose` |
| `bash .vscode/ros.sh pylance` | Atualiza o autocomplete Python das interfaces | Só se o autocomplete de uma mensagem sumir (o `build` já faz sozinho) | — |
| `installdeps` | Instala dependências dos `package.xml` | Só quando adicionar uma dependência nova | `rosdep install --from-paths src --ignore-src -r -y` |
| `refresh` | Recarrega o ambiente do workspace NESTE terminal | Só se usar `ros2 run`/`ros2 launch` sem o wrapper depois de compilar algo novo | `source install/local_setup.zsh` |
| `clean_auto` | Apaga `build/install/log` (pede confirmação) | Raramente, se algo parecer corrompido | `rm -rf build install log` |
| `bash .vscode/ros.sh help` | Lista todos os comandos do `ros.sh` | Esqueceu algum | — |

`ros2 topic`, `ros2 node`, `ros2 param`, `ros2 bag` e qualquer outro subcomando continuam batendo
direto no `ros2` de verdade — só `run` e `launch` passam pelo wrapper.

### Fora do workspace (vêm do `zshrc` dos dotfiles)

| Comando | Onde | Faz o quê |
|---|---|---|
| `inject_vscode [pasta]` | Container | Copia este `.vscode` para um workspace novo (não sobrescreve nada) |
| `dotfiles_no_container <container> [usuario]` | Host | Leva zsh, p10k e estes aliases para um container já rodando (ex.: do laboratório) |

## Cada comando em detalhe

### `build` / `buildpkg` / `buildrelease` — compilar

```bash
build                        # tudo, Debug
buildpkg meu_pacote          # só esse pacote, Debug
buildpkg pkg_a pkg_b         # mais de um pacote de uma vez, com Debug
buildrelease                 # tudo, otimizado
```

**Debug vs Release**: `Debug` compila com `-g -O0` (símbolos de depuração, sem otimização — o que
o `F5`/GDB precisa). `Release` compila com `-O3`, sem símbolos — mais rápido em tempo de execução,
mas sem `F5` funcionando direito depois. Só afeta C++; Python não é compilado.

`--symlink-install` já vem embutido em todo build — não precisa adicionar, e não tem
incompatibilidade nenhuma em usar.

Se precisar de uma flag do CMake que o `ros.sh` não previu (tipo `-DMINHA_OPCAO=ON`), rode o
colcon direto, com tudo dentro de um único `--cmake-args`, e depois atualize o autocomplete:

```bash
colcon build --symlink-install --cmake-args -DCMAKE_BUILD_TYPE=Debug -DCMAKE_EXPORT_COMPILE_COMMANDS=ON -DMINHA_OPCAO=ON
bash .vscode/ros.sh merge
```

### `ros2 run` / `bringup` — rodar

```bash
ros2 run meu_pacote meu_pacote
ros2 run meu_pacote meu_pacote --ros-args -p raio:=2.0
bringup meu_pacote bringup.launch.py
bringup meu_pacote bringup.launch.py use_sim_time:=true raio:=2.0
```
`ros2 run`/`ros2 launch` sempre carregam o `install/setup.bash` na hora, fresquinho — nunca
precisa dar `refresh` antes de usar esses dois.

### `runtests` — testes automáticos

```bash
runtests
bash .vscode/ros.sh test --packages-select meu_pacote
```
Exige um `build`/`buildpkg` feito antes do pacote (senão dá "Has this package been built
before?"). Se você ainda não escreveu nenhum teste, o que ele roda são os verificadores de estilo
dos templates do `ros2 pkg create` — pode ignorar por enquanto, nada depende disso.

### `installdeps` — dependências

```bash
installdeps
```
Lê os `<depend>` de cada `package.xml` em `src/` e instala o que faltar. Só é preciso depois de
adicionar uma dependência nova — não faz parte do ciclo normal de build.

### `refresh` — recarregar o ambiente

```bash
refresh
```
Carrega o `install/local_setup.zsh` do workspace onde você está. Só necessário se você chamar
`ros2 run`/`ros2 launch` **sem** passar pelo wrapper acima (ou usar `ros2 topic echo` com uma
mensagem customizada recém-compilada) num terminal que já estava aberto antes do build. Num
terminal novo, o `zshrc` já carrega sozinho o workspace de `$ROS_WS_DIR`, se ele estiver definido.

### `clean_auto` — apagar tudo

```bash
clean_auto
```
Pede confirmação (`s`/`N`) antes de apagar `build/`, `install/` e `log/`. Depois, rode `build` de
novo do zero.

## Pelo VS Code, sem terminal

- `Ctrl+Shift+B` → mesma coisa que `build`
- `F5` → roda com breakpoint (preenche pacote/executável quando pedir). Na aba "Run and Debug",
  escolha antes qual:
  - **Debug node (C++)** / **(C++, com params)** — nó C++ com gdb (o segundo pede um `.yaml` de parâmetros)
  - **Attach to process (C++)** — se pendura num nó que já está rodando (ex.: subido por `bringup`);
    em Docker exige `--cap-add=SYS_PTRACE` ou `--privileged` no `docker run`
  - **Debug node (Python)** — nó Python com debugpy
- `Ctrl+Shift+P` → "Tasks: Run Task" → lista todas as tasks (build Debug/Release, build package,
  merge compile_commands, autocomplete Python, rosdep, test, run, launch, clean)
- `Ctrl+Shift+P` → "Tasks: Run Test Task" → roda todos os testes

## Container Docker

No `robotics_ros_pedro_joao` (em outros projetos, os nomes dos scripts podem mudar):

```bash
docker/scripts/build.sh   # reconstrói a imagem — só depois de editar o robot.dockerfile
docker/scripts/run.sh     # recria o container (--rm: sempre nasce fresco, sem precisar apagar nada)
```
Isso não tem nada a ver com o ciclo de compilar/rodar código — só entra em cena quando o
Dockerfile muda. Container novo do laboratório: veja `GUIA_NOVO_CONTAINER_LAB.md` no `meus-dotfiles`.

## Nomeando um alias novo, sem se enrascar

Antes de criar um alias novo, rode `command -v nome_pensado` no terminal. Se vier vazio, é
seguro. Se vier algo, esse nome já é um comando/palavra reservada de verdade (ex.: `test`,
`rosdep`, `ros2`), e um alias com esse nome ia esconder o de verdade sempre que você digitasse.

## Problemas já vistos e a causa

| Sintoma | Causa | Solução |
|---|---|---|
| `from meu_pacote_interfaces.msg import X` sem autocomplete / sublinhado no Python | O código Python das interfaces só existe em `install/` depois do build, e o Pylance só olha os caminhos de `python.analysis.extraPaths` | Rode `build` (ele atualiza a lista sozinho) ou `bash .vscode/ros.sh pylance`. Nada de copiar caminho na mão |
| `compile_commands.json` com 0 bytes | Nunca rodou um build com `-DCMAKE_EXPORT_COMPILE_COMMANDS=ON` | Rode `build` uma vez |
| `RUN rosdep init` falha no `docker build` com "already exists" | A imagem base `ros:jazzy` já vem com o rosdep inicializado | No Dockerfile: `RUN [ -e /etc/ros/rosdep/sources.list.d/20-default.list ] || rosdep init` |
| Extensões do VS Code pedindo pra instalar de novo toda vez | Container é `--rm` (efêmero); `~/.vscode-server` nasce vazio a cada container novo | Montar `~/.vscode-server` como volume no `run.sh` (o `robotics_ros` já faz). Sem isso, o VS Code ainda reinstala sozinho as extensões que lembra para aquela imagem |
| F5 não abre / gdb não encontrado | `gdb` não estava no container | O `install.sh` dos dotfiles instala (`dotfiles_no_container` de novo); de vez: adicionar `gdb` ao Dockerfile e reconstruir |
