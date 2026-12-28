# bloody-hell

**English summary.** bloody-hell picks the agent, provider and model of many
Orca bots and projects at once. It ships a native GUI (Blood `ui`, wgpu/Vulkan) and a
CLI for agents (`--json`, `--dry-run`, stable exit codes). It is written in
[Blood](https://github.com/anomalyco/blood), a pre-alpha language. Linux first. MIT licensed.

---

![Tela do bloody-hell: seleção em lote de bots, projetos, agentes, provedores e modelos](docs/screenshot.png)

bloody-hell é uma ferramenta para escolher **agente, provedor e modelo** de vários bots e projetos do Orca
de uma vez (seleção em lote). Tem duas interfaces:

- `bloody-hell-gui`: janela nativa feita com a lib `ui` do Blood. Você marca bots e projetos (ou grupos
  deles), escolhe agente/provedor/modelo e aplica.
- `bloody-hell`: CLI para agentes e scripts, com saída `--json`, `--dry-run` e códigos de saída estáveis.

Por baixo, tudo vira chamadas ao `orca` (`orca bot set`, `orca agent launch`, `orca bot list` etc.).

## Como o Orca guarda essas escolhas

- **Bots:** `orca bot set --bot NOME [--agent A] [--model ID] [--effort E]` é o único jeito de mudar. O
  `orca bot list` mostra o agente, mas não o modelo; o modelo só é confirmado pela resposta JSON do próprio
  `bot set`. O bloody-hell guarda o que aplicou num arquivo de estado local para mostrar na lista.
- **Projetos:** o Orca não tem modelo por projeto. A escolha fica no estado do bloody-hell e é usada por
  `launch`, que roda `orca agent launch --agent A --model M --worktree path:<checkout>`.
- **Provedor:** é o prefixo do id do modelo (`alibaba/glm-5.1` → `alibaba`). A lista vem de
  `orca agent models`.
- **kiro:** o Orca não lista modelos do kiro; eles vêm de `kiro-cli chat --list-models --format json` e
  aparecem como `kiro/<id>`. `kiro/auto` sempre aparece e é pré-selecionado ao escolher o provedor ou o
  agente kiro. O prefixo `kiro/` é removido ao chamar o `orca`. `orca agent launch` não aceita `--model` para
  o kiro, então `launch` omite o modelo nesse caso.

## Requisitos

- Linux x86-64 (glibc 2.27+); só foi testado no Ubuntu com GNOME.
- [Blood](https://github.com/anomalyco/blood) 0.0.25 (`blood --version`).
- Clang 16+ para a CLI; **Clang 19+** para a GUI (testado com Clang 21).
- GUI: driver Vulkan, [wgpu-native v29](https://github.com/gfx-rs/wgpu-native/releases) e as bibliotecas de
  desenvolvimento de Wayland, XCB, xkbcommon, FreeType, HarfBuzz e Fontconfig.
- `orca` (CLI do Orca) no `PATH`, ou indicado por variável de ambiente.
- Opcionais:
  - `wl-copy`, `xclip` ou `xsel`: botões de copiar.
  - `ydotool` com `ydotoold` rodando e `gsettings`: Minimizar/Maximizar no GNOME/Wayland (no X11 usam
    `xdotool` e `wmctrl`).
  - `kiro-cli`: lista de modelos do kiro.
  - `python3`: só para o orca falso dos testes e2e.

## Instalação

```sh
# 1. Blood (baixa o instalador oficial; leia antes: tools/install/install.sh no repo do Blood)
sh tools/install-blood.sh
export PATH="$HOME/.blood/bin:$PATH"

# 2. Clang (Ubuntu/Debian)
sudo apt install clang lld

# 3. wgpu-native v29, só para a GUI. O Blood não aceita headers fora dos caminhos do sistema,
#    então copie para /usr/local:
curl -LO https://github.com/gfx-rs/wgpu-native/releases/download/v29.0.1.1/wgpu-linux-x86_64-release.zip
unzip wgpu-linux-x86_64-release.zip -d wgpu
sudo mkdir -p /usr/local/include/webgpu
sudo cp wgpu/include/webgpu/* /usr/local/include/webgpu/
sudo cp wgpu/lib/libwgpu_native.so /usr/local/lib/ && sudo ldconfig

# 4. Compilar
make            # bin/bloody-hell e bin/bloody-hell-gui
make cli        # só a CLI (sem GPU)
make install    # copia os dois para ~/.local/bin
```

## Rodar a GUI

```sh
cd gui && blood run                 # compila e abre
bin/bloody-hell-gui                 # binário de `make gui`
bin/bloody-hell-gui --fixtures core/fixtures   # dados de exemplo, sempre em dry-run
```

Opções: `--fixtures DIR`, `--state ARQUIVO`, `--groups ARQUIVO`.

### Atalho no GNOME

O diretório `packaging/` tem um lançador genérico, um `.desktop` de exemplo e o ícone:

```sh
install -Dm755 packaging/bloody-hell-gui ~/.local/bin/bloody-hell-gui
install -Dm644 packaging/bloody-hell.svg ~/.local/share/icons/hicolor/scalable/apps/bloody-hell.svg
install -Dm644 packaging/bloody-hell.desktop ~/.local/share/applications/bloody-hell.desktop
# Edite Exec= no .desktop para o caminho absoluto do lançador (arquivos .desktop não expandem $HOME)
# e defina BLOODY_HELL_DIR se o checkout não estiver em ~/bloody-hell.
```

O lançador roda `bin/bloody-hell-gui` se ele existir, senão `blood run` dentro de `gui/`. Se você usar
`make install`, ele instala o binário com o mesmo nome em `~/.local/bin`; escolha um dos dois.

### Uso da GUI

- Colunas: bots, projetos, agente, provedor, modelo. Bots e projetos têm caixa de filtro própria; outra caixa
  filtra provedores e modelos. Os filtros não diferenciam maiúsculas e buscam por trecho.
- **Grupos:** painel com caixa de nome (cria, renomeia e filtra), listas de grupos de bots e de projetos
  (Enter ou clique soma ou tira os membros da seleção) e botões: criar a partir da seleção, renomear, excluir,
  adicionar/remover seleção, trocar tipo.
- **Modo:** abre em modo **REAL** (Apply executa o `orca`). O selo no topo mostra `MODE: REAL` ou
  `MODE: DRY-RUN`; o interruptor Dry-run alterna. Com `--fixtures` é sempre dry-run.
- **Apply** fica desativado, com o motivo ao lado, até haver algo escolhido (agente, provedor, modelo ou
  esforço) e algum bot ou projeto marcado.
- O modelo é revalidado contra o agente de cada alvo. Uma linha avisa quantos alvos aceitam o modelo; um
  modelo que nenhum aceita é descartado. O interruptor "Skip incompatible" aplica só os compatíveis.
- Depois de aplicar, a saída mostra por bot: status, exit code, tempo e o que o `orca` confirmou, e um
  resumo `N applied, M failed`. A lista de bots é relida.
- Botões: Copy output, Copy error, Copy log path, Minimize, Close. O caminho do log aparece no rodapé.

### Janela e Apply

- **Redimensionar no GNOME/Wayland:** o backend Wayland do Blood pede decorações ao compositor
  (`xdg-decoration`, server-side) e não desenha moldura própria nem chama `xdg_toplevel.resize`. O GNOME
  (mutter) não oferece `xdg-decoration`, então nessa combinação a janela fica sem barra de título e sem bordas
  arrastáveis. Por isso, no GNOME com Wayland, a GUI se reinicia sozinha em X11 (XWayland): aí o mutter
  desenha a moldura normal (minimizar, maximizar, fechar, bordas e cantos arrastáveis, duplo clique no título)
  e respeita o tamanho mínimo. `BLOODY_HELL_BACKEND=wayland` mantém Wayland (sem moldura: use Alt+F10 para
  maximizar e Alt+F8 + setas para redimensionar pelo teclado); `BLOODY_HELL_BACKEND=x11` força X11 em
  qualquer desktop.
- Botão **Maximize** (e Ctrl+M) alterna maximizar: `wmctrl` no X11, ou o atalho do GNOME via `ydotool` no
  Wayland. **F11** alterna tela cheia.
- A janela pode ser redimensionada e maximizada; o mínimo é 1100x720. As colunas de agente e provedor e os
  painéis de grupos e de saída crescem com a janela; bots, projetos e modelos ocupam o resto. Nomes longos
  demais para a coluna terminam em `...`; a linha abaixo das colunas mostra o texto completo do item sob o
  cursor do teclado. `BLOODY_HELL_WINDOW=LxA` (ex.: `1920x1080`) define o tamanho inicial.
- Preview e Apply montam **um comando da CLI** (`bh set bots --group 'Todos exceto orca' --agent kiro --provider kiro --json`,
  e `set projects` para projetos) e o executam uma vez. Grupos totalmente marcados viram `--group`, os demais
  bots marcados viram `--bot A,B`, tudo marcado vira `--all`; `--skip-incompatible` e `--dry-run` entram quando
  ligados, e `--state`/`--groups`/`--fixtures` só quando diferem do padrão. O comando aparece no topo da saída,
  numa linha acima dela e no log; o botão "Copy command" (ou Ctrl+Shift+C) copia só ele, com aspas certas para
  colar no shell. O programa mostrado é `bh` se existir no `PATH`, senão `bloody-hell` no `PATH`, senão o caminho
  do binário (`BLOODY_HELL_CLI` força outro). A GUI lê a resposta `--json` e mostra o resultado por bot.
- Enquanto a CLI roda, Apply, Preview e Reload ficam desativados e o selo mostra "Running ...". A chamada é
  única e bloqueante: a janela desenha "Running" antes de começar, mas só volta a responder (e a mostrar o
  resultado por bot) quando a CLI termina; não há mais progresso "n de m".

### Atalhos de teclado da GUI

| Tecla | Ação |
|---|---|
| ↑ / ↓ | move o cursor `>` na lista com foco; no topo de uma lista, ↑ vai para a caixa de filtro dela |
| ← / → | painel anterior / próximo |
| Tab / Shift+Tab | próximo / anterior painel (circular), incluindo as caixas de texto |
| Enter | marca/desmarca, escolhe ou aciona o item sob o cursor; numa caixa de texto, vai para a lista seguinte |
| Ctrl+M | maximizar / restaurar |
| F11 | tela cheia |
| Ctrl+Shift+C | copia o último comando (Preview/Apply) |
| Ctrl+C | copia as linhas selecionadas da saída, ou a saída toda (quando nenhuma caixa de texto tem seleção) |
| Shift+↑ / Shift+↓ | seleciona linhas da saída |
| Ctrl+A / Esc | seleciona toda a saída / limpa a seleção |

O painel com foco tem `[*]` no título. A linha de ações também é navegável: Dry-run, Preview, Apply, Reload,
Copy output, Copy log path, Minimize, Close e Skip incompatible.

## CLI para agentes

```text
bloody-hell [--json] [--fixtures DIR] [--state ARQ] [--groups ARQ] COMANDO

list bots|projects|agents|models|providers [--agent A] [--provider P] [--filter TEXTO]
set bots     (--bot N[,N].. | --group G.. | --all) [--agent A] [--provider P] [--model M] [--effort E]
             [--dry-run] [--skip-incompatible] [--no-validate]
set projects (--project N[,N].. | --group G.. | --all) [mesmas opções]
launch (--project N | --group G) [--prompt TEXTO] [--dry-run]
group list [--kind bots|projects]
group show|create|delete NOME --kind K        (create aceita --member N[,N])
group rename ANTIGO NOVO --kind K
group add|remove NOME --kind K --member N[,N]
log-path
help
```

Exemplos:

```sh
bloody-hell --json list providers
bloody-hell --json list models --agent kiro --filter auto
bloody-hell set bots --bot Ana,Bia --provider alibaba --model glm-5.1 --dry-run --json
bloody-hell set bots --group Time --agent kiro --provider kiro            # kiro/auto
bloody-hell set bots --all --model deepseek/deepseek-chat --skip-incompatible
bloody-hell group create Time --kind bots --member Ana,Bia
bloody-hell launch --project web --prompt 'rode os testes' --dry-run
```

- Nomes não diferenciam maiúsculas e casam por nome ou id. Projetos também casam por caminho do checkout.
- `--group` é repetível e soma-se a `--bot`/`--project`. Membros que não existem mais são ignorados com aviso
  (e continuam no arquivo).
- `--model default` / `--effort default` voltam ao padrão do agente.
- `--dry-run` mostra o plano e os comandos `orca` sem mudar nada. `--fixtures DIR` lê saídas gravadas do
  `orca` (`bots.json`, `projects.json`, `repos.json`, `agents.json`, `models.json`, `kiro-models.json`) e é
  sempre somente leitura.
- **Validação por agente:** cada alvo é checado contra o catálogo do seu agente antes de qualquer execução.
  Se algum não aceitar o modelo, o lote inteiro é recusado (nada é aplicado) e a mensagem diz qual bot e qual
  agente. `--skip-incompatible` aplica só os compatíveis e marca os outros como `skipped`.
- **Resultado real:** uma ação só é `applied` com exit 0 **e** quando o JSON do `orca` mostra o agente/modelo
  pedidos. Senão é `failed` (com o stderr), `diverged` (o orca respondeu outra coisa) ou `unverified` (exit 0
  sem JSON legível).
- Com `--json`, toda resposta tem `"ok"`; erros saem como `{"ok":false,"error":{"code","message","exit"}}`.

| Código | Significado |
|---|---|
| 0 | ok |
| 1 | falha do orca ou de I/O (todas as ações falharam), arquivo de grupos corrompido |
| 2 | uso errado (opção, nome de grupo vazio/duplicado, nada para aplicar, `--fixtures` sem `--dry-run`) |
| 3 | bot, projeto, grupo ou modelo não encontrado/incompatível; o lote é recusado antes de rodar |
| 4 | parte aplicada, parte falhou |

### Grupos de bots pela CLI

Crie o grupo e depois aplique agente/modelo a ele:

```sh
# 1. Criar o grupo com os membros
bloody-hell group create Time --kind bots --member Ana,Bia

# 2. Aplicar agente/modelo ao grupo (teste antes com --dry-run)
bloody-hell set bots --group Time --agent kiro --provider kiro --dry-run
bloody-hell set bots --group Time --agent kiro --provider kiro          # kiro/auto
bloody-hell set bots --group Time --model deepseek/deepseek-chat --skip-incompatible
```

Gerenciar grupos:

```sh
bloody-hell group list --kind bots
bloody-hell group show Time --kind bots
bloody-hell group add Time --kind bots --member Carla
bloody-hell group remove Time --kind bots --member Bia
bloody-hell group rename Time Equipe --kind bots
bloody-hell group delete Equipe --kind bots
```

- `--group` é repetível e soma-se a `--bot`: `--group A --group B --bot Eva` aplica a todos de A e B mais Eva.
- Sem `--skip-incompatible`, se algum bot não aceitar o modelo nada é aplicado (exit 3).
- CLI e GUI usam o mesmo arquivo de grupos; um grupo criado na GUI funciona na CLI. `BLOODY_HELL_GROUPS`
  aponta para outro arquivo.
- Se `bloody-hell` não estiver no `PATH`, use `bin/bloody-hell` no checkout. Se a CLI não achar o `orca`,
  exporte `BLOODY_HELL_ORCA` com o caminho dele.

## Variáveis de ambiente

| Variável | Uso |
|---|---|
| `BLOODY_HELL_ORCA` | comando do `orca` (prioridade máxima) |
| `ORCA_CLI_COMMAND` | comando do `orca` se a anterior não existir; pode ter argumentos separados por espaço |
| `KIRO_CLI_COMMAND` | comando do `kiro-cli` |
| `BLOODY_HELL_STATE` | arquivo de estado |
| `BLOODY_HELL_LOG` | arquivo de log |
| `BLOODY_HELL_GROUPS` | arquivo de grupos |
| `XDG_CONFIG_HOME` | base do arquivo de grupos |
| `XDG_STATE_HOME` | base do log |
| `XDG_SESSION_TYPE`, `XDG_CURRENT_DESKTOP` | escolhem como minimizar (X11 + xdotool, ou GNOME/Wayland + ydotool) |
| `BLOODY_HELL_CLI` | CLI que a GUI executa (padrão: `bh` ou `bloody-hell` no `PATH`, ou o binário ao lado) |
| `BLOODY_HELL_BACKEND` | `wayland` ou `x11`; vazio = X11 no GNOME com Wayland (para ter moldura redimensionável) |
| `BLOODY_HELL_WINDOW` | tamanho inicial da janela da GUI, `LxA` em pontos |
| `YDOTOOL_SOCKET` | socket do `ydotoold`, se não estiver num local padrão |

## Arquivos

| Arquivo | Padrão |
|---|---|
| Estado (escolhas aplicadas, modelo por projeto) | `~/.config/bloody-hell/state.json` |
| Grupos (escrita atômica) | `$XDG_CONFIG_HOME/bloody-hell/groups.json`, senão `~/.config/bloody-hell/groups.json` |
| Log | `$XDG_STATE_HOME/bloody-hell/gui.log`, senão `~/.local/state/bloody-hell/gui.log` |

O log tem uma linha por evento: `timestamp NÍVEL mensagem`. Ele registra ações da GUI, cada comando `orca` com
exit code, duração, confirmação e início da saída, falhas de clipboard e de minimizar, e resultados da CLI.
Tokens, `--pairing-code`, `orca://pair...` e pares `key=`/`secret=`/`password=` são mascarados. Com
256 KiB o arquivo vira `gui.log.1` e recomeça. `bloody-hell log-path` mostra o caminho.

## Limites conhecidos

- O modelo de um bot não pode ser relido do Orca (`orca bot list` não mostra modelo); só a resposta do
  `bot set` o confirma.
- Agentes sem catálogo próprio (`opencode2`, `hermes`) são validados contra o catálogo do `opencode`; o host
  do Orca faz a validação final.
- Minimizar: a lib `ui` não tem API para isso. No GNOME/Wayland o botão liga o atalho `<Super>h` por meio
  segundo, aperta via `ydotool` e restaura o atalho original. Em outros ambientes mostra um aviso.
- Apply não usa outra thread: as tarefas do Blood são escopadas (precisam terminar dentro do escopo que as
  cria) e os canais e `Shared` que uma thread de fundo usaria são lineares e não podem ficar no estado do
  `ui.app`. A GUI dispara a CLI por um timer depois de desenhar "Running ..."; durante a chamada a janela não
  responde.
- Os comandos de copiar têm limite de 2 s por ferramenta (`wl-copy` pode travar esperando foco no
  GNOME/Wayland); se uma falhar, a próxima é tentada.
- A lib `ui` do Blood não tem texto somente leitura selecionável (só campos editáveis e um editor completo
  preso à janela). Por isso a caixa de saída seleciona **linhas inteiras**: arraste o mouse sobre as linhas,
  clique numa linha, Shift+↑/↓ aumenta ou diminui, Ctrl+A seleciona tudo, Esc limpa. Ctrl+C e "Copy
  selection/output" copiam a seleção (ou a saída toda, sem seleção); "Copy command" / Ctrl+Shift+C copiam só o
  comando. Não dá para selecionar parte de uma linha.
- Os botões de grupo agem em um tipo por vez ("Switch kind"). Excluir grupo não pede confirmação.
- Renomear um bot ou projeto no Orca faz os membros de grupo aparecerem como ausentes.

## Testes

```sh
blood test                  # testes unitários (core e gui)
make e2e                    # tests/cli.sh: CLI contra fixtures e um orca falso (tests/fake-orca)
blood check && blood lint
```

Os testes nunca chamam o Orca real: usam `core/fixtures` e `tests/fake-orca`, que simula `bot set`/`bot list`
com um arquivo de estado temporário.

## Status

O Blood é **pré-alpha** (sem compatibilidade garantida antes da 1.0); este projeto acompanha a versão 0.0.25 e
pode quebrar com atualizações do compilador ou da lib `ui`.

## Licença

[MIT](LICENSE) © 2026 Evandro Junior
