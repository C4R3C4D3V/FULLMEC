# FULLMEC

**EDITOR DE HANDLING IN-GAME** para FiveM (standalone, sem QBCore/ESX/menu framework) — abre o `/fullmec` dentro de um veículo e ajusta a handling dele ao vivo, com sliders travados, dicas reais por classe, sugestão do carro real parecido, diagnóstico, XML e persistência em arquivo.

## Novidades da v1.25.0

- **Detector de tuning LSCustoms**: o painel mostra no topo o que está instalado no carro agora (motor, freios, câmbio, suspensão, blindagem e turbo) — `FULL TUNING`, `tunado NN%` ou `padrão de fábrica`.
- **Ideal para o carro tunado**: a barra de diagnóstico passou a calcular o alvo realista com o tuning aplicado (motor ~+8%/nível + ~9% de turbo, freio ~+8%/nível) e diz se a força/freio estão curtos ou exagerados **para o carro como ele está tunado**.
- **Calibrar considera o tune**: com tuning instalado, o botão Calibrar sobe a força do motor e do freio proporcionalmente antes de preencher os sliders.

## Novidades da v1.24.0

- **Ao vivo de verdade** — todo ajuste é aplicado no carro na hora, sem confirmar nada. Arrastou, virou.
- **Fechar salva sozinho** — ao fechar o menu (ESC, ✕, sair do carro ou até resource reiniciado), o ajuste que estava na tela é gravado no servidor sozinho. Quem esquece de apertar Salvar não perde nada. Se você não mexeu, não grava nada.
- **Recriação automática** — número de marchas (e peso, quando o client não tem a native de massa) é coisa que o jogo só monta no nascimento do carro: o FULLMEC **recria o carro sozinho** 600 ms depois do ajuste. Você continua dentro, no mesmo banco, e o carro leva placa, cor, **tuning do LSCustoms**, neon, vidros, pneus furados, vida e combustível.
- **Calibrar (ler o carro)** — um botão que olha a **classe** e o **nome do modelo**, acha o carro real parecido (fichas em `realistic.lua`) e preenche os sliders dentro das faixas de dica: padrão realista do GTA V. O que a ficha não entrega vem da mediana da classe medida nos `handling.meta` do servidor (`hints.lua`).
- **Barra de diagnóstico** — contador de comportamento do carro: muito mole, muito duro, peso alto/baixo para a classe, freio fraco **para o peso**, grip que derrapa de repente, câmbio que não dá a relação, amortecedor trocado, curso de suspensão, tendência de capotar, quanto o carro vai sofrer na batida — tudo medido contra a faixa da classe, atualizado a cada arrasto.
- **"Forçar no servidor" saiu do menu** — não precisa mais: salvar já grava no arquivo do carro (com `add_filesystem_permission FULLMEC write <resource>`) e o start do servidor refaz tudo sozinho (`fullmec_force` continua no console para o caso raro de mão).

## Como funciona

| Caminho | O que faz |
|---|---|
| `/fullmec` | abre o editor no veículo em que você está (banco do motorista) |
| `Salvar` | grava o tune no servidor e **reescreve a entrada no `handling.meta` do pack do carro** (original guardado em `BACKUPS/`); sem permissão de escrita, vale pelo `data/handling.meta` do FULLMEC (`data_file HANDLING_FILE`) |
| `Calibrar` | lê o carro e preenche tudo com o padrão realista da classe |
| aba `XML` | gera o bloco `CHandlingData` para colar em qualquer `handling.meta`, ou importa um |
| abas `vehicles.meta` / `carcols.meta` | editam o arquivo real do pack (com travas e backup) |

O servidor **nunca confia** no que o menu manda: todo valor passa por `min`/`max` do `config.lua` antes de chegar no carro ou no arquivo.

## Nomes de handling que o jogo lê

O jogo procura a handling pelo `<handlingId>` do `vehicles.meta`, não pelo nome do painel (que o jogo corta em 11 caracteres e renomeia em packs). O FULLMEC resolve isso sozinho, na ordem: `Config.HandlingNames` → `<handlingId>` lido do vehicles.meta → nome confirmado pelo hash. `fullmec_names`, `fullmec_duplicatas` e `fullmec_verificar` mostram o que está valendo.

## Instalação

1. Copie a pasta `FULLMEC` para `resources/`.
2. No `server.cfg`, antes dos `ensure`:
   ```cfg
   ensure FULLMEC
   # para o Salvar gravar dentro do pack de cada carro:
   add_filesystem_permission FULLMEC write JOMCVEHICLES
   add_filesystem_permission FULLMEC write NAOMEUPACK
   ```
3. Donos: em `config.lua`, `Config.OwnerIds = { 1, 13017 }` (IDs de servidor). Outros são liberados na aba **Acesso** do menu, por identificador (`license:`/`steam:`/`discord:`), ou pelo console: `fullmec_allow license:...`.
4. Níveis de staff (dono → diretor → adm → mod → sup) entram sozinhos por QBCore ou ACE (`adminnv1` a `adminnv5`).

## Console

| Comando | O que faz |
|---|---|
| `fullmec_verificar` | pergunta ao jogo o que ele montou de cada tune salvo |
| `fullmec_names` | mostra o nome real de handling de cada tune |
| `fullmec_duplicatas` | onde cada `<handlingName>` existe (o quê está duplicado em qual resource) |
| `fullmec_persistir` | grava todos os tunes nos arquivos dos carros e tira a duplicata do override |
| `fullmec_reindex` | refaz o índice depois de adicionar/trocar um pack |
| `fullmec_force` | reescreve arquivos e manda todos os clients reaplicarem (modo console) |

## Configuração

Tudo o que importa está em **`config.lua`**: travas por slider, permissões, níveis, dicas, margem do carro real, autosave (`Config.AutoSaveOnClose`), recriação automática (`Config.AutoRebuild`) e o comportamento do start. As notas expandiram moram em `config_notas_dicas.lua` e `config_notas_handling.lua`.

## Histórico de versões

- **1.25.0** — detector de tuning LSCustoms (FULL TUNING / tunado NN% / fábrica) e ideal realista calculado com o tune aplicado; Calibrar considera o tuning.
- **1.24.0** — ao vivo sem confirmação; fechar salva sozinho; recriação automática (marchas/peso) mantendo LSCustoms, placa e ocupantes; botão **Calibrar** (lê classe + nome e calibra nas dicas); barra de diagnóstico (mole/duro/tomba/buga); botão "Forçar no servidor" removido; duplicata do `saves.json` limpa; correção do backup que gravava `\n` literal.
- **1.23.x** — dicas por classe medidas no servidor, sugestão do carro real, `handlingId` resolvido do vehicles.meta, dedupe de handling, abas vehicles.meta/carcols.meta, aba Moto (CBikeHandlingData).
