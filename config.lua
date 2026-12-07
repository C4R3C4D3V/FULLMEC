--[[
    FULLMEC - Editor de handling in-game
    =====================================================================
    ESTE É O ÚNICO ARQUIVO QUE VOCÊ PRECISA MEXER PARA PERSONALIZAR.

    - Opções gerais ........ logo abaixo
    - Limites (min / max) .. em cada campo da lista Config.Fields
      (é aqui que ficam as "travas" para o carro não bugar nem crashar)
    - Textos do menu ....... campos "label", "desc" e "tip" de cada item
    - Faixa de dica ........ hints.lua (números reais por classe; é gerado, e não trava nada)
--]]

Config = {}

-- Aparece no topo do menu (ex.: "INFERNUS · v1.5.4").
-- Se abrir o menu e NÃO tiver o "· v..." no nome do carro, o seu FiveM ainda está
-- carregando o html antigo: apague a pasta de cache do cliente (veja o README).
Config.Version = '1.25.0'

-- Crédito mostrado no topo do menu, ao lado da versão. Deixe '' para esconder.
Config.Credit = 'By: C4R3C4'

-- true = desenhos de oficina no fundo do menu (engrenagens, mola, pistão, pneu...)
-- false = fundo liso, só o vidro
Config.Decor = true

-- ============================================================================
-- DICAS: a faixa translúcida em cada barra (NADA aqui trava ou força)
-- ============================================================================
-- Em cada slider aparece uma faixa dourada: a zona onde os carros REAIS daquela classe
-- ficam, medida nos handling.meta deste servidor (hints.lua, arquivo gerado).
-- Ela é uma SUPSIÇÃO de leitura, não uma trava:
--   dentro da faixa  = "pode manter"        abaixo = "vale subir"
--   acima da faixa   = "vale descer"        fora das duas = "balancear"
-- Você continua podendo arrastar do min ao max de Config.Fields, que é onde mora a
-- trava de segurança. Explicado em detalhe em docs/config_notas_dicas.lua.
--
-- true = os menus abrem com a faixa ligada (o botão "Dicas" no topo liga/desliga na hora)
Config.ShowRealHints = true

-- 2 = faixa dourada (zona típica, 25%..75%) + halo roxo (o que existe de verdade na rua,
--     2%..98%) + risquinho na mediana.  1 = só a zona típica.
Config.RealHintBands = 2

-- true = cada slider mostra também a SUGESTÃO DO CARRO REAL, que vem de realistic.lua: um
-- arquivo pesquisado na internet (no formato "realistic handling <nome>" + ficha do
-- fabricante) e convertido para os campos do handling.meta. O painel desenha a linha do alvo
-- e a faixa de margem, e escreve no rodapé da linha de onde cada número saiu.
-- É DICA, não botão: nada é escrito no carro, no tune ou no arquivo por causa dela. O
-- servidor também avalia a handling ORIGINAL do carro (a que o jogo montou no spawn) e põe
-- os três lado a lado: fábrica / sugestão / o que você deixou.
Config.ShowRealistic = true

-- 0.10 = 10% para CADA lado do valor sugerido (a faixa vai de 90% a 110% do número da ficha).
-- 0 = só a linha do alvo, sem faixa. Nunca passa do min/max do Config.Fields (a trava real).
Config.RealisticMargin = 0.10

-- Nome da classe que aparece na dica. A chave é o número que GetVehicleClass devolve —
-- repare nos furos do enum do GTA V: 13 = bicicleta, 14 = barco, 15 = heli, 16 = avião,
-- 17 = serviço, 18 = emergência, 19 = MILITAR, 20 = comercial, 21 = trem, 22 = fórmula.
Config.ClassNames = {
    [0] = 'Compacto', [1] = 'Sedan', [2] = 'SUV', [3] = 'Cupê', [4] = 'Muscle',
    [5] = 'Clássico esportivo', [6] = 'Esportivo', [7] = 'Superesportivo', [8] = 'Moto',
    [9] = 'Off-road', [10] = 'Industrial', [11] = 'Utilitário', [12] = 'Van',
    [13] = 'Bicicleta', [14] = 'Barco', [15] = 'Helicóptero', [16] = 'Avião',
    [17] = 'Serviço', [18] = 'Emergência', [19] = 'Militar', [20] = 'Comercial',
    [21] = 'Trem', [22] = 'Fórmula',
}

-- Comando que abre o menu (digite /fullmec dentro de um carro, no banco do motorista)
Config.Command = 'fullmec'

-- true  = só quem tem permissão abre e salva (RECOMENDADO)
-- false = qualquer jogador abre (NÃO use em servidor aberto)
Config.UsePermissions = true

-- DONOS do FULLMEC (IDs de servidor, o número que aparece no scoreboard/chat).
-- Podem abrir, salvar, apagar tune e gerenciar a aba "Acesso". São fixos: a própria
-- aba não consegue removê-los. Se você perder esses IDs, libere seu identificador
-- pelo console do servidor: fullmec_allow license:...
Config.OwnerIds = { 1, 13017 }

-- Os demais liberados ficam em data/perms.json (criado sozinho), cadastrados pela aba
-- "Acesso" do menu e guardados por identificador (license/steam/discord/fivem). Como o
-- identificador não muda, o acesso continua valendo depois de relogar.
-- O FULLMEC é standalone: não usa QBCore, ESX, ACE, grupo, banco nem outro resource.

-- ----------------------------------------------------------------------------
-- ENTRAR POR NÍVEL DE ADMIN (staff do servidor, sem cadastrar um por um)
-- ----------------------------------------------------------------------------
-- true = além de dono e da lista do menu, quem tem nível de staff entra sozinho.
-- Continua standalone: se o qb-core não estiver ligado, essa etapa simplesmente não roda
-- (nenhum erro, nenhum travamento) e só vale dono + aba Acesso + ACE.
Config.UseAdminLevels = true

-- A ESCADA DE NÍVEIS. rank 1 = o mais alto (dono), 5 = o mais baixo (suporte).
-- É assim que o FULLMEC ordena: quanto MENOR o número, MAIS ele pode.
-- name = o nome que o seu admin usa | label = o nome bonito que aparece no menu e no console.
Config.AdminRanks = {
    { rank = 1, name = 'dono',    label = 'DONO' },
    { rank = 2, name = 'diretor', label = 'DIRETOR' },
    { rank = 3, name = 'adm',     label = 'ADMIN' },
    { rank = 4, name = 'mod',     label = 'MOD' },
    { rank = 5, name = 'sup',     label = 'SUP' },
}

-- Até que nível ABRE o editor. 5 = os cinco níveis entram. 3 = só dono, diretor e adm.
-- Quem está na aba Acesso e quem tem as permissões ACE genéricas abaixo entra SEMPRE (foi
-- doado à mão); esses dois caminhos nunca ganham gerência.
Config.MinRankToUse = 5

-- Até que nível GERENCIA: a aba Acesso e as abas vehicles.meta / carcols.meta
-- (que escrevem no arquivo real do pack do carro).
-- 2 = dono e diretor. 1 = só o dono.
Config.MinRankToManage = 2

-- Cada nível também é aceito pelas grafias com número, sem você precisar saber o nome exato
-- que está no banco. Para o rank 3, por exemplo, valem:
--   adminnv3, admin-nivel-3, admin_nivel_3, adminnivel3, admin-nv-3, admin3,
--   nv3, nivel3, level3, lvl3, rank3, grade3, grau3, staff3, helper3
-- e os nomes: adm, admin, (e os apelidos abaixo).
Config.AdminLevelWords = { 'admin', 'staff', 'helper', 'nivel', 'nv', 'level', 'lvl', 'rank', 'grade', 'grau' }

-- Apelidos que apontam para um nível, quando o seu banco ainda usa outro nome
-- (o void-admin de hoje guarda 'mod' = 1, 'admin' = 2, 'god' = 3 na tabela dele).
-- A chave é o nome como está no banco; o valor é o rank do FULLMEC.
Config.AdminRankAliases = {
    god = 1, dono = 1,
    diretor = 2,
    admin = 3, adm = 3,
    mod = 4,
    sup = 5, suporte = 5,
}

-- Permissões ACE testadas com a native IsPlayerAceAllowed (é o jeito que o FiveM responde
-- para "esse jogador é admin?"). No seu server.cfg, `add_ace group.admin command allow` já
-- faz todo membro do group.admin passar por 'command.fullmec' / 'command' — essas liberam o
-- EDITOR, mas não a parte de gerência (para gerência, use as permissões de nível abaixo).
-- Para dar um NÍVEL pelo ACE, faça no server.cfg:
--   add_ace group.adminnv3 adminnv3 allow
--   add_principal identifier.fivem:XXXXXX group.adminnv3
-- (o FULLMEC testa adminnv1..adminnv5, admin-nivel-1..5, adminnivel1..5, nv1..5, nivel1..5,
--  level1..5 e rank1..5)
-- Lista vazia = não testar ACE.
Config.AcePermissions = { 'command.fullmec', 'fullmec.use', 'fullmec.admin', 'command' }

-- Quantos ms a decisão de permissão fica em cache por jogador. Baixo = muda na hora quando
-- você promove alguém no painel; alto = menos trabalho no servidor.
Config.AdminCacheMs = 5000

-- true = só abre se você estiver no banco do MOTORISTA
Config.RequireDriverSeat = true

-- true = quando alguém dirige um carro que tem tune salvo, o handling salvo é aplicado sozinho
Config.AutoApplySaved = true

-- 0 envia sem debounce; o tempo real depende do NUI, do jogo e da rede.
Config.ApplyDelayMs = 0

-- Quantos milissegundos a caixa do resumo (a que abre no "Atualizar handling" e diz o que
-- pegou x o que só pega recriando o carro) fica na tela antes de FECHAR SOZINHA e liberar
-- as barras. 5000 = 5 segundos. 0 = deixa aberta até você clicar no ✕.
Config.ResultHoldMs = 5000

-- true = além de escrever no handling, ajusta a MASSA REAL pela physics (SetEntityMass).
-- SetVehicleHandlingFloat sozinho muda o número no handling, mas o jogo continua usando a
-- massa que foi calculada quando o carro foi criado. Sem isto, mexer em "Peso do carro"
-- praticamente não dá para sentir.
-- Obs.: o SET_ENTITY_MASS não existe em todas as versões do client. Quando ele falta, o
-- FULLMEC ignora essa etapa (nada quebra) e o peso novo só vale depois de "Recriar carro",
-- porque o carro recriado nasce lendo o fMass do handling.
Config.ForceMass = true

-- true = cada "Salvar" também regrava data/handling.meta com TODOS os tunes salvos.
-- Esse arquivo é declarado como data_file HANDLING_FILE no fxmanifest: o jogo passa a usar
-- aqueles números como a handling ORIGINAL do modelo, para todos os jogadores, desde o spawn,
-- sem o script mexer em nada. É o único jeito de deixar permanente (flags e câmbio inclusos),
-- porque o handling.meta do jogo fica dentro de RPF e não pode ser editado.
-- Depois de salvar, rode restart FULLMEC para os clients pegarem o arquivo novo.
Config.WriteHandlingMeta = true

-- ============================================================================
-- QUAL NOME O JOGO USA PARA A HANDLING DESTE CARRO
-- ============================================================================
-- O jogo NÃO procura a handling pelo nome do carro: ele procura pelo <handlingId>
-- que está escrito no vehicles.meta do modelo. O nome que aparece no topo do FULLMEC
-- vem de GetDisplayNameFromVehicleModel (o gameName), e os dois NÃO são iguais em
-- todo carro. O caso real deste servidor: o Sanchez mostra "SANCHEZ01", mas o
-- vehicles.meta dele diz <handlingId>SANCHEZ</handlingId>. Um override escrito
-- <handlingName>SANCHEZ01</handlingName> não é lido por carro nenhum: a handling
-- editada parece salvar, o menu mostra o valor, mas depois de reiniciar o carro
-- volta ao de fábrica.
--
-- O FULLMEC resolve isso sozinho, nesta ordem:
--   1) esta tabela (correção manual, manda em tudo);
--   2) o <handlingId> do vehicles.meta do resource do carro (carro addon = exato);
--   3) o nome do modelo confirmado pelo hash (SANCHEZ01 -> sanchez -> SANCHEZ);
--   4) o nome que aparece no menu (como era antes).
--
-- Chave = o nome que aparece no painel (ou o hash do modelo, entre aspas).
-- Valor = o nome de handling.meta que o jogo deve encontrar.
--
-- As três linhas JOMC abaixo são tunos salvos ANTES da renomeação dos modelos
-- (9/11 21:47): o tune ficou guardado pela hash do nome velho (CBR15/HDIRON883/YZ652026),
-- que hoje nenhum carro usa mais. Sem a correção, o override escreve um <handlingName>
-- que nenhum veículo lê e o tune vira letra morta. Com ela, o tune volta a valer no
-- modelo renomeado E em qualquer outro carro que leia a mesma handling.
Config.HandlingNames = {
    SANCHEZ01 = 'SANCHEZ',
    CBR15     = 'CBRJOMC',
    HDIRON883 = 'IRONJOMC',
    YZ652026  = 'YZJOMC',
}

-- ============================================================================
-- NOME DE SPAWN (o topo do painel) E TUNE POR HANDLING
-- ============================================================================
-- Resolve nome de spawn e handlingId nos arquivos declarados pelos resources iniciados.
Config.UseVehicleIndex = true

-- true = o que você mexe no painel é aplicado também nos outros carros que usam a mesma
-- handling (não só no carro em que você salvou). Manda sobre o índice acima.
Config.ApplyToAllCars = true

-- Reaplica no start sem abrir o menu nem substituir os veículos dos jogadores.
Config.BootForceAll = true

-- true = no Salvar, no fullmec_persistir e no start, o FULLMEC apaga a DUPLICATA da
-- handling daquele carro nos outros resources e deixa UMA entrada só valendo: a que está com
-- os números do FULLMEC (o handling.meta do pack dono do carro; se o pack não pode ser
-- escrito, o data/handling.meta do próprio FULLMEC).
-- Por que isto existe: o jogo monta uma entrada por <handlingName>. Com duas (a de fábrica
-- do pack e a do override), qual vale depende da ordem de montagem dos resources -- é isso
-- que faz o carro "voltar ao normal" depois do restart sem explicação. Sem duplicata não
-- existe sorteio.
-- Todo arquivo é copiado para BACKUPS antes de mexer, e a cópia de fábrica nunca é
-- sobrescrita: apagar duplicata tem volta. Se a permissão de escrita faltar, nada é apagado
-- e o console diz exatamente a linha que falta no server.cfg.
Config.DedupeHandling = true

-- true = o painel mostra, ao lado do nome do carro, o nome de handling que o jogo
-- vai ler. Deixe ligado: é assim que se vê quando o nome de exibição é diferente.
Config.ShowHandlingName = true

-- true = cada "Salvar" também SUBSTITUI a handling original do carro NO RESOURCE DE ONDE ELA VEIO
-- (o handling.meta que veio junto com o modelo, ex.: M3BLINDADA/data/handling.meta).
-- O servidor acha a entrada pelo <handlingName>, troca só os campos editados (o resto do arquivo
-- fica igual) e guarda o arquivo ORIGINAL em BACKUPS antes de mexer.
-- O backup é feito UMA vez e nunca é sobrescrito: ele é sempre o arquivo de fábrica.
-- Depois de gravar, o tune NÃO é repetido no data/handling.meta do FULLMEC: o jogo monta uma
-- entrada por <handlingName>, e ter duas (a do carro e a do script) deixa quem vale na mercê da
-- ordem de start dos resources. Onde a linha mora, a partir daqui, é no arquivo do carro.
-- Reinicie o resource do carro (não o FULLMEC) para o jogo reler o arquivo novo.
--
-- IMPORTANTE (FiveM novo, artifact 28954+): o servidor bloqueia escrita de um resource
-- dentro de outro por padrão. Para a substituição acontecer, coloque no server.cfg
-- (antes dos ensure):
--   add_filesystem_permission FULLMEC write <nome do resource do carro>
-- Sem essa linha o arquivo do carro fica intocado e o tune volta a valer pelo
-- data/handling.meta do FULLMEC (que continua tendo a entrada, para não perder nada).
-- Só vale pelo data/handling.meta do FULLMEC nos carros do GTA: a handling deles fica no RPF
-- do jogo, não existe arquivo de resource para escrever.
-- false = nunca escreve no carro; só grava no data/handling.meta do FULLMEC.
Config.PatchSourceHandling = true

-- Pasta (dentro do FULLMEC) onde o handling original de cada carro é guardado, junto com a
-- cópia do data/handling.meta do próprio FULLMEC antes de cada mudança. A pasta precisa
-- existir: o FiveM não cria diretório ao gravar. BACKUP_HANDLING era o nome antigo e o
-- conteúdo é migrado sozinho no start.
Config.BackupFolder = 'BACKUPS'

-- ============================================================================
-- FORÇAR O SERVIDOR A USAR AS HANDLINGS EDITADAS (o que "volta ao normal" no RR)
-- ============================================================================
-- true = no START do servidor o FULLMEC refaz a persistência de tudo sozinho:
--   1) regrava data/handling.meta (override) a partir do saves.json;
--   2) reescreve a entrada de cada tune dentro do handling.meta do resource do carro;
--   3) avisa no console qual resource ainda está BLOQUEADO e a linha exata que falta
--      no server.cfg (add_filesystem_permission FULLMEC write <resource>).
-- É isto que faz o carro nascer com a handling editada depois de reiniciar o servidor,
-- sem depender de o script aplicar nada na hora.
Config.ForceAtBoot = true

-- true = aplica o tune salvo em TODO carro daquele modelo que aparecer no mapa, no frame
-- em que ele nasce (não só quando alguém senta no banco do motorista). É a garantia de
-- que, mesmo quando o arquivo do carro não pode ser reescrito (sandbox do FiveM) ou quando
-- outro resource reescreve a handling, o que vale em jogo é a handling editada no FULLMEC.
-- Esta opção MANDA sobre Config.AutoApplySaved: com ela ligada, o tune é aplicado mesmo em
-- carro vazio (NPC, garagem, drift). Desligue aqui se quiser que só o motorista receba o tune.
Config.ForceHandling = true

-- Intervalo (ms) da varredura que procura carros tunados nascidos sem o script ver.
-- Baixo = recupera rápido; alto = menos trabalho no client. 2000 é o ponto equilibrado.
Config.ForceSweepMs = 2000

-- true = reafirma o tune a cada Config.HoldEveryMs no carro que você está dirigindo.
-- Use isto se outro resource (garagem, qb-vehicles, script de drift...) estiver resetando
-- o handling e você sente que "voltou sozinho". Falso = só aplica quando você mexe.
Config.HoldTune = true
Config.HoldEveryMs = 2000

-- Confere todos os campos com native nos veículos tunados e corrige divergências a cada HoldEveryMs.
Config.HoldAllCars = true

-- true = mostra o botão "Recriar carro" no menu. Ele refaz o veículo no mesmo lugar
-- (mesma placa, cor, tuning, vida, combustível e ocupantes) para o jogo recalcular o câmbio.
Config.AllowRebuild = true

-- Recriação automática troca a entidade e pode quebrar referências de garagens; prefira o recálculo por native.
Config.RebuildOnDrive = false

-- true = ao FECHAR o FULLMEC (ESC, ✕, ou o menu fechando porque você saiu do carro), o
-- ajuste que está valendo na sua tela é SALVO sozinho, sem apertar Salvar. Se você não mexeu
-- em nada, ele não grava nada (não cria tune inútil).
Config.AutoSaveOnClose = true

-- true = aplicou um ajuste que o jogo SÓ monta quando o carro nasce (número de marchas; e o
-- peso, quando o client não tem a native de massa), o FULLMEC RECRIA o carro sozinho:
-- você continua dentro, no mesmo banco, e o carro leva junto placa, cor, tuning do LSCustoms,
-- neon, vidros, pneus furados, vida e combustível. Botão "Recriar carro" continua existindo.
-- Peso com native de massa disponível NÃO recria: ele já muda ao vivo na física do carro.
Config.AutoRebuild = true

-- true = depois de cada "Salvar" o FULLMEC PERGUNTA SOZINHO
-- ao jogo o que ele montou (mesma checagem do comando fullmec_verificar) e só abre a boca se
-- algo não bateu com o que foi salvo. Você não precisa ficar de olho nem digitar comando.
-- false = só verifica quando você chamar fullmec_verificar.
Config.AutoVerify = true

-- Quanto tempo esperar depois do salvamento antes de verificar (ms). O arquivo é reescrito no
-- mesmo instante do Salvar, mas os clients precisam receber o tune novo primeiro.
Config.AutoVerifyDelayMs = 4000

-- Quanto tempo a checagem espera as respostas dos clients (ms). Rede ruim = aumentar.
Config.AutoVerifyWaitMs = 3000

-- Campos que o jogo só monta no nascimento do carro. O painel marca o selo "recria" neles,
-- e (com Config.AutoRebuild ligado) o FULLMEC recria o carro sozinho quando você os mexe.
Config.NeedsRebuild = { 'nInitialDriveGears' }

-- Valores padrão que aparecem na caixa de XML (flags não têm slider, são texto).
-- Você pode editar essas flags na aba XML do menu.
Config.DefaultFlags = {
    modelFlags    = '440010',
    handlingFlags = '0',
    damageFlags   = '0',
    ai            = 'AVERAGE',
    advancedFlags = '40000',
}

-- Valores padrão do bloco CCarHandlingData usados quando o tune não tem o campo.
-- Os três campos abaixo TÊM slider na aba Extras (Config.Fields). Esta lista serve de
-- reserva: tune salvo antes desses sliders existirem cai aqui em vez de virar 0.
-- São os valores padrão dos carros comuns do GTA V.
Config.CCarDefaults = {
    { key = 'fBackEndPopUpCarImpulseMult',      value = 0.1 },
    { key = 'fBackEndPopUpBuildingImpulseMult', value = 0.03 },
    { key = 'fBackEndPopUpMaxDeltaSpeed',       value = 0.6 },
}

-- Valores padrão do bloco CBikeHandlingData (é aqui que mora o empinar da moto).
-- Usados quando o tune não tem o campo, e como base da aba Moto. Estes números são de
-- uma moto esportiva do GTA V (akuma/bati): se você tunar uma moto muito diferente, o
-- ideal é que o valor venha do arquivo do próprio pack (moto addon), não daqui.
-- Valores de CBikeHandlingData usados quando a moto é do GTA (o jogo não devolve esses
-- números por script e não existe arquivo para ler). São os números REAIS do Sanchez.
Config.BikeDefaults = {
    { key = 'fLeanFwdCOMMult',                 value = 0 },
    { key = 'fLeanFwdForceMult',               value = 12 },
    { key = 'fLeanBakCOMMult',                 value = 0 },
    { key = 'fLeanBakForceMult',               value = 13.5 },
    { key = 'fMaxBankAngle',                   value = 40 },
    { key = 'fFullAnimAngle',                  value = 38 },
    { key = 'fDesLeanReturnFrac',              value = 0.1 },
    { key = 'fStickLeanMult',                  value = 1 },
    { key = 'fBrakingStabilityMult',           value = -1.5 },
    { key = 'fInAirSteerMult',                 value = -2.5 },
    { key = 'fWheelieBalancePoint',            value = 10 },
    { key = 'fStoppieBalancePoint',            value = -10 },
    { key = 'fWheelieSteerMult',               value = -0.5 },
    { key = 'fRearBalanceMult',                value = 60 },
    { key = 'fFrontBalanceMult',               value = 85 },
    { key = 'fBikeGroundSideFrictionMult',     value = 1.4 },
    { key = 'fBikeWheelGroundSideFrictionMult', value = 1.1 },
    { key = 'fBikeOnStandLeanAngle',           value = -15 },
    { key = 'fBikeOnStandSteerAngle',          value = 0.3 },
    { key = 'fJumpForce',                      value = 0 },
}

-- [[
--     VALORES DE FÁBRICA DE CADA MOTO (referência real, medida nos arquivos deste servidor)
--     ---------------------------------------------------------------------
--     Quando o FULLMEC regrava a handling de uma moto no data/handling.meta, o bloco
--     CBikeHandlingData inteiro é reescrito: campo que não estiver aqui vira ZERO, e a moto
--     perde a inclinação (fica impossível de pilotar). Esta tabela é o "original" de cada
--     modelo, para o menu mostrar e para o arquivo não destruir o que você não mexeu.
--     Extraída de: [carros]/VEICULOS/garagem/l20021/data/handling.meta (cópia fiel dos
--     números do GTA), + os packs de moto addon deste servidor.
--     Se você instalar uma moto nova e ela não estiver aqui, o FULLMEC usa Config.BikeDefaults.
-- ]]
Config.BikeRefs = {
    AKUMA = { fLeanFwdCOMMult = 0, fLeanFwdForceMult = 12.25, fLeanBakCOMMult = 0, fLeanBakForceMult = 13, fMaxBankAngle = 42, fFullAnimAngle = 38, fDesLeanReturnFrac = 0.16, fStickLeanMult = 1, fBrakingStabilityMult = -1, fInAirSteerMult = -2.5, fWheelieBalancePoint = 8, fStoppieBalancePoint = -10, fWheelieSteerMult = -0.5, fRearBalanceMult = 65, fFrontBalanceMult = 85, fBikeGroundSideFrictionMult = 1.4, fBikeWheelGroundSideFrictionMult = 1.1, fBikeOnStandLeanAngle = -15, fBikeOnStandSteerAngle = 0.3, fJumpForce = 0 },
    BAGGER = { fLeanFwdCOMMult = 0, fLeanFwdForceMult = 4.5, fLeanBakCOMMult = 0, fLeanBakForceMult = 7.5, fMaxBankAngle = 38, fFullAnimAngle = 38, fDesLeanReturnFrac = 0.19, fStickLeanMult = 1, fBrakingStabilityMult = -1, fInAirSteerMult = -2.5, fWheelieBalancePoint = 10, fStoppieBalancePoint = -10, fWheelieSteerMult = -0.5, fRearBalanceMult = 60, fFrontBalanceMult = 85, fBikeGroundSideFrictionMult = 1.4, fBikeWheelGroundSideFrictionMult = 1.1, fBikeOnStandLeanAngle = -10, fBikeOnStandSteerAngle = 0.45, fJumpForce = 0 },
    BATI = { fLeanFwdCOMMult = 0, fLeanFwdForceMult = 12.25, fLeanBakCOMMult = 0, fLeanBakForceMult = 13, fMaxBankAngle = 38, fFullAnimAngle = 38, fDesLeanReturnFrac = 0.16, fStickLeanMult = 1, fBrakingStabilityMult = -1, fInAirSteerMult = -2.5, fWheelieBalancePoint = 10, fStoppieBalancePoint = -10, fWheelieSteerMult = -0.5, fRearBalanceMult = 60, fFrontBalanceMult = 85, fBikeGroundSideFrictionMult = 1.4, fBikeWheelGroundSideFrictionMult = 1.1, fBikeOnStandLeanAngle = -10.85, fBikeOnStandSteerAngle = 0.3, fJumpForce = 0 },
    BLAZER = { fLeanFwdCOMMult = 0.15, fLeanFwdForceMult = 1, fLeanBakCOMMult = 0.2, fLeanBakForceMult = 1, fMaxBankAngle = 25, fFullAnimAngle = 0, fDesLeanReturnFrac = 0.11, fStickLeanMult = 0.5, fBrakingStabilityMult = 0, fInAirSteerMult = -1.2, fWheelieBalancePoint = 0, fStoppieBalancePoint = 0, fWheelieSteerMult = 0, fRearBalanceMult = 0, fFrontBalanceMult = 0, fBikeGroundSideFrictionMult = 1.4, fBikeWheelGroundSideFrictionMult = 1.1, fBikeOnStandLeanAngle = 0, fBikeOnStandSteerAngle = 0, fJumpForce = 0 },
    BLAZER2 = { fLeanFwdCOMMult = 0.15, fLeanFwdForceMult = 1, fLeanBakCOMMult = 0.2, fLeanBakForceMult = 1, fMaxBankAngle = 25, fFullAnimAngle = 0, fDesLeanReturnFrac = 0.11, fStickLeanMult = 0.5, fBrakingStabilityMult = 0, fInAirSteerMult = -1.2, fWheelieBalancePoint = 0, fStoppieBalancePoint = 0, fWheelieSteerMult = 0, fRearBalanceMult = 0, fFrontBalanceMult = 0, fBikeGroundSideFrictionMult = 1.4, fBikeWheelGroundSideFrictionMult = 1.1, fBikeOnStandLeanAngle = 0, fBikeOnStandSteerAngle = 0, fJumpForce = 0 },
    BM500X = { fLeanFwdCOMMult = 0, fLeanFwdForceMult = 12.5, fLeanBakCOMMult = 0, fLeanBakForceMult = 11.5, fMaxBankAngle = 42, fFullAnimAngle = 38, fDesLeanReturnFrac = 0.1, fStickLeanMult = 1, fBrakingStabilityMult = -1.5, fInAirSteerMult = -2.5, fWheelieBalancePoint = 30, fStoppieBalancePoint = -20, fWheelieSteerMult = -20.5, fRearBalanceMult = 100, fFrontBalanceMult = 65, fBikeGroundSideFrictionMult = 1.4, fBikeWheelGroundSideFrictionMult = 1.1, fBikeOnStandLeanAngle = -15, fBikeOnStandSteerAngle = 0.3, fJumpForce = 0 },
    BM500XT = { fLeanFwdCOMMult = 0, fLeanFwdForceMult = 12.5, fLeanBakCOMMult = 0, fLeanBakForceMult = 11.5, fMaxBankAngle = 42, fFullAnimAngle = 38, fDesLeanReturnFrac = 0.1, fStickLeanMult = 1, fBrakingStabilityMult = -1.5, fInAirSteerMult = -2.5, fWheelieBalancePoint = 30, fStoppieBalancePoint = -20, fWheelieSteerMult = -20.5, fRearBalanceMult = 100, fFrontBalanceMult = 65, fBikeGroundSideFrictionMult = 1.4, fBikeWheelGroundSideFrictionMult = 1.1, fBikeOnStandLeanAngle = -15, fBikeOnStandSteerAngle = 0.3, fJumpForce = 0 },
    BMX = { fLeanFwdCOMMult = 0, fLeanFwdForceMult = 28.5, fLeanBakCOMMult = 0, fLeanBakForceMult = 40, fMaxBankAngle = 20, fFullAnimAngle = 28, fDesLeanReturnFrac = 0.14, fStickLeanMult = 1, fBrakingStabilityMult = -8, fInAirSteerMult = -9, fWheelieBalancePoint = 8, fStoppieBalancePoint = -10, fWheelieSteerMult = -0.5, fRearBalanceMult = 200, fFrontBalanceMult = 145, fBikeGroundSideFrictionMult = 1.4, fBikeWheelGroundSideFrictionMult = 1.1, fBikeOnStandLeanAngle = 6.3, fBikeOnStandSteerAngle = 0.3, fJumpForce = 4 },
    CARBON = { fLeanFwdCOMMult = 0, fLeanFwdForceMult = 12.25, fLeanBakCOMMult = 0, fLeanBakForceMult = 13.5, fMaxBankAngle = 42, fFullAnimAngle = 38, fDesLeanReturnFrac = 0.15, fStickLeanMult = 1, fBrakingStabilityMult = -1, fInAirSteerMult = -2.5, fWheelieBalancePoint = 10, fStoppieBalancePoint = -10, fWheelieSteerMult = -0.5, fRearBalanceMult = 60, fFrontBalanceMult = 85, fBikeGroundSideFrictionMult = 1.4, fBikeWheelGroundSideFrictionMult = 1.1, fBikeOnStandLeanAngle = -15, fBikeOnStandSteerAngle = 0.3, fJumpForce = 0 },
    CRUISER = { fLeanFwdCOMMult = 0, fLeanFwdForceMult = 20.5, fLeanBakCOMMult = 0, fLeanBakForceMult = 28, fMaxBankAngle = 10, fFullAnimAngle = 28, fDesLeanReturnFrac = 0.145, fStickLeanMult = 1, fBrakingStabilityMult = -8, fInAirSteerMult = -4.5, fWheelieBalancePoint = 8, fStoppieBalancePoint = -10, fWheelieSteerMult = -0.5, fRearBalanceMult = 180, fFrontBalanceMult = 145, fBikeGroundSideFrictionMult = 1.4, fBikeWheelGroundSideFrictionMult = 1.1, fBikeOnStandLeanAngle = -10, fBikeOnStandSteerAngle = 0.3, fJumpForce = 0 },
    DAEMON = { fLeanFwdCOMMult = 0, fLeanFwdForceMult = 9.25, fLeanBakCOMMult = 0, fLeanBakForceMult = 10, fMaxBankAngle = 35, fFullAnimAngle = 38, fDesLeanReturnFrac = 0.18, fStickLeanMult = 1, fBrakingStabilityMult = -1, fInAirSteerMult = -2.5, fWheelieBalancePoint = 10, fStoppieBalancePoint = -10, fWheelieSteerMult = -0.5, fRearBalanceMult = 60, fFrontBalanceMult = 85, fBikeGroundSideFrictionMult = 1.4, fBikeWheelGroundSideFrictionMult = 1.1, fBikeOnStandLeanAngle = -15, fBikeOnStandSteerAngle = 0.3, fJumpForce = 0 },
    DOUBLE = { fLeanFwdCOMMult = 0, fLeanFwdForceMult = 10.25, fLeanBakCOMMult = 0, fLeanBakForceMult = 11.5, fMaxBankAngle = 43, fFullAnimAngle = 38, fDesLeanReturnFrac = 0.16, fStickLeanMult = 1, fBrakingStabilityMult = -1, fInAirSteerMult = -2.5, fWheelieBalancePoint = 10, fStoppieBalancePoint = -10, fWheelieSteerMult = -0.5, fRearBalanceMult = 60, fFrontBalanceMult = 85, fBikeGroundSideFrictionMult = 1.4, fBikeWheelGroundSideFrictionMult = 1.1, fBikeOnStandLeanAngle = -15, fBikeOnStandSteerAngle = 0.3, fJumpForce = 0 },
    FAGGIO = { fLeanFwdCOMMult = 0, fLeanFwdForceMult = 11.75, fLeanBakCOMMult = 0, fLeanBakForceMult = 11.15, fMaxBankAngle = 30, fFullAnimAngle = 38, fDesLeanReturnFrac = 0.14, fStickLeanMult = 1, fBrakingStabilityMult = -1, fInAirSteerMult = -2.5, fWheelieBalancePoint = 5, fStoppieBalancePoint = -10, fWheelieSteerMult = -0.5, fRearBalanceMult = 25, fFrontBalanceMult = 85, fBikeGroundSideFrictionMult = 1.4, fBikeWheelGroundSideFrictionMult = 1.1, fBikeOnStandLeanAngle = -15, fBikeOnStandSteerAngle = 0.3, fJumpForce = 0 },
    FIXTER = { fLeanFwdCOMMult = 0, fLeanFwdForceMult = 6.5, fLeanBakCOMMult = 0, fLeanBakForceMult = 6, fMaxBankAngle = 20, fFullAnimAngle = 45, fDesLeanReturnFrac = 0.3, fStickLeanMult = 1, fBrakingStabilityMult = -8, fInAirSteerMult = -5.5, fWheelieBalancePoint = 2, fStoppieBalancePoint = -2, fWheelieSteerMult = -0.5, fRearBalanceMult = 60, fFrontBalanceMult = 85, fBikeGroundSideFrictionMult = 1.4, fBikeWheelGroundSideFrictionMult = 1.1, fBikeOnStandLeanAngle = -10, fBikeOnStandSteerAngle = 0.3, fJumpForce = 0 },
    HEXER = { fLeanFwdCOMMult = 0, fLeanFwdForceMult = 7.25, fLeanBakCOMMult = 0, fLeanBakForceMult = 10, fMaxBankAngle = 35, fFullAnimAngle = 38, fDesLeanReturnFrac = 0.18, fStickLeanMult = 1, fBrakingStabilityMult = -1, fInAirSteerMult = -2.5, fWheelieBalancePoint = 10, fStoppieBalancePoint = -10, fWheelieSteerMult = -0.5, fRearBalanceMult = 60, fFrontBalanceMult = 85, fBikeGroundSideFrictionMult = 1.4, fBikeWheelGroundSideFrictionMult = 1.1, fBikeOnStandLeanAngle = -10, fBikeOnStandSteerAngle = 0.3, fJumpForce = 0 },
    INNOVAT = { fLeanFwdCOMMult = 0, fLeanFwdForceMult = 7.25, fLeanBakCOMMult = 0, fLeanBakForceMult = 11.5, fMaxBankAngle = 35, fFullAnimAngle = 38, fDesLeanReturnFrac = 0.18, fStickLeanMult = 1, fBrakingStabilityMult = -1, fInAirSteerMult = -2.5, fWheelieBalancePoint = 10, fStoppieBalancePoint = -10, fWheelieSteerMult = -0.5, fRearBalanceMult = 60, fFrontBalanceMult = 85, fBikeGroundSideFrictionMult = 1.4, fBikeWheelGroundSideFrictionMult = 1.1, fBikeOnStandLeanAngle = -10, fBikeOnStandSteerAngle = 0.3, fJumpForce = 0 },
    K1250POL = { fLeanFwdCOMMult = 0.05, fLeanFwdForceMult = 0.35, fLeanBakCOMMult = 0.08, fLeanBakForceMult = 0.35, fMaxBankAngle = 45, fFullAnimAngle = 40, fDesLeanReturnFrac = 0.35, fStickLeanMult = 0.75, fBrakingStabilityMult = -1.6, fInAirSteerMult = -0.2, fWheelieBalancePoint = 0.45, fStoppieBalancePoint = -0.35, fWheelieSteerMult = -0.4, fRearBalanceMult = 1, fFrontBalanceMult = 1, fBikeGroundSideFrictionMult = 1.4, fBikeWheelGroundSideFrictionMult = 1.1, fBikeOnStandLeanAngle = -10.85, fBikeOnStandSteerAngle = 0.3, fJumpForce = 0 },
    MOTOBM = { fLeanFwdCOMMult = 0, fLeanFwdForceMult = 13.25, fLeanBakCOMMult = 0, fLeanBakForceMult = 13.5, fMaxBankAngle = 38, fFullAnimAngle = 60, fDesLeanReturnFrac = 0.3, fStickLeanMult = 1, fBrakingStabilityMult = -1, fInAirSteerMult = -6.5, fWheelieBalancePoint = 13, fStoppieBalancePoint = -13, fWheelieSteerMult = -27, fRearBalanceMult = 60, fFrontBalanceMult = 85, fBikeGroundSideFrictionMult = 1.4, fBikeWheelGroundSideFrictionMult = 1.1, fBikeOnStandLeanAngle = -15, fBikeOnStandSteerAngle = 0.3, fJumpForce = 0 },
    NEMESIS = { fLeanFwdCOMMult = 0, fLeanFwdForceMult = 14.25, fLeanBakCOMMult = 0, fLeanBakForceMult = 15, fMaxBankAngle = 40, fFullAnimAngle = 38, fDesLeanReturnFrac = 0.17, fStickLeanMult = 1, fBrakingStabilityMult = -1, fInAirSteerMult = -2.5, fWheelieBalancePoint = 10, fStoppieBalancePoint = -10, fWheelieSteerMult = -0.5, fRearBalanceMult = 60, fFrontBalanceMult = 85, fBikeGroundSideFrictionMult = 1.4, fBikeWheelGroundSideFrictionMult = 1.1, fBikeOnStandLeanAngle = -15, fBikeOnStandSteerAngle = 0.3, fJumpForce = 0 },
    PCJ = { fLeanFwdCOMMult = 0, fLeanFwdForceMult = 12, fLeanBakCOMMult = 0, fLeanBakForceMult = 12, fMaxBankAngle = 40, fFullAnimAngle = 38, fDesLeanReturnFrac = 0.17, fStickLeanMult = 1, fBrakingStabilityMult = -1, fInAirSteerMult = -2.5, fWheelieBalancePoint = 10, fStoppieBalancePoint = -10, fWheelieSteerMult = -0.5, fRearBalanceMult = 60, fFrontBalanceMult = 85, fBikeGroundSideFrictionMult = 1.4, fBikeWheelGroundSideFrictionMult = 1.1, fBikeOnStandLeanAngle = -15, fBikeOnStandSteerAngle = 0.3, fJumpForce = 0 },
    POLICEB = { fLeanFwdCOMMult = 0, fLeanFwdForceMult = 4, fLeanBakCOMMult = 0, fLeanBakForceMult = 6.5, fMaxBankAngle = 38, fFullAnimAngle = 38, fDesLeanReturnFrac = 0.24, fStickLeanMult = 1, fBrakingStabilityMult = -1, fInAirSteerMult = -2.5, fWheelieBalancePoint = 10, fStoppieBalancePoint = -10, fWheelieSteerMult = -0.5, fRearBalanceMult = 60, fFrontBalanceMult = 85, fBikeGroundSideFrictionMult = 1.4, fBikeWheelGroundSideFrictionMult = 1.1, fBikeOnStandLeanAngle = -10, fBikeOnStandSteerAngle = 0.45, fJumpForce = 0 },
    RUFFIAN = { fLeanFwdCOMMult = 0, fLeanFwdForceMult = 12.25, fLeanBakCOMMult = 0, fLeanBakForceMult = 13, fMaxBankAngle = 41, fFullAnimAngle = 38, fDesLeanReturnFrac = 0.16, fStickLeanMult = 1, fBrakingStabilityMult = -1, fInAirSteerMult = -2.5, fWheelieBalancePoint = 10, fStoppieBalancePoint = -10, fWheelieSteerMult = -0.5, fRearBalanceMult = 60, fFrontBalanceMult = 85, fBikeGroundSideFrictionMult = 1.4, fBikeWheelGroundSideFrictionMult = 1.1, fBikeOnStandLeanAngle = -15, fBikeOnStandSteerAngle = 0.3, fJumpForce = 0 },
    SANCHEZ = { fLeanFwdCOMMult = 0, fLeanFwdForceMult = 12, fLeanBakCOMMult = 0, fLeanBakForceMult = 13.5, fMaxBankAngle = 40, fFullAnimAngle = 38, fDesLeanReturnFrac = 0.1, fStickLeanMult = 1, fBrakingStabilityMult = -1.5, fInAirSteerMult = -2.5, fWheelieBalancePoint = 10, fStoppieBalancePoint = -10, fWheelieSteerMult = -0.5, fRearBalanceMult = 60, fFrontBalanceMult = 85, fBikeGroundSideFrictionMult = 1.4, fBikeWheelGroundSideFrictionMult = 1.1, fBikeOnStandLeanAngle = -15, fBikeOnStandSteerAngle = 0.3, fJumpForce = 0 },
    SCORCHER = { fLeanFwdCOMMult = 0, fLeanFwdForceMult = 20.5, fLeanBakCOMMult = 0, fLeanBakForceMult = 17, fMaxBankAngle = 20, fFullAnimAngle = 28, fDesLeanReturnFrac = 0.13, fStickLeanMult = 1, fBrakingStabilityMult = -1.2, fInAirSteerMult = -6.5, fWheelieBalancePoint = 10, fStoppieBalancePoint = -10, fWheelieSteerMult = -0.5, fRearBalanceMult = 40, fFrontBalanceMult = 125, fBikeGroundSideFrictionMult = 1.4, fBikeWheelGroundSideFrictionMult = 1.1, fBikeOnStandLeanAngle = -10, fBikeOnStandSteerAngle = 0.3, fJumpForce = 3.2 },
    SEASHARK = { fLeanFwdCOMMult = 0.08, fLeanFwdForceMult = 1, fLeanBakCOMMult = 0.15, fLeanBakForceMult = 1, fMaxBankAngle = 35, fFullAnimAngle = 0, fDesLeanReturnFrac = 0.11, fStickLeanMult = 1, fBrakingStabilityMult = 0, fInAirSteerMult = -1, fWheelieBalancePoint = 0, fStoppieBalancePoint = 0, fWheelieSteerMult = 0, fRearBalanceMult = 0, fFrontBalanceMult = 0, fBikeGroundSideFrictionMult = 1.4, fBikeWheelGroundSideFrictionMult = 1.1, fBikeOnStandLeanAngle = 0, fBikeOnStandSteerAngle = 0, fJumpForce = 0 },
    TRIBIKE = { fLeanFwdCOMMult = 0, fLeanFwdForceMult = 6.5, fLeanBakCOMMult = 0, fLeanBakForceMult = 6, fMaxBankAngle = 20, fFullAnimAngle = 45, fDesLeanReturnFrac = 0.28, fStickLeanMult = 1, fBrakingStabilityMult = -8, fInAirSteerMult = -3.5, fWheelieBalancePoint = 2, fStoppieBalancePoint = -2, fWheelieSteerMult = -0.5, fRearBalanceMult = 60, fFrontBalanceMult = 85, fBikeGroundSideFrictionMult = 1.4, fBikeWheelGroundSideFrictionMult = 1.1, fBikeOnStandLeanAngle = -10, fBikeOnStandSteerAngle = 0.3, fJumpForce = 0 },
    VADER = { fLeanFwdCOMMult = 0, fLeanFwdForceMult = 11, fLeanBakCOMMult = 0, fLeanBakForceMult = 12.5, fMaxBankAngle = 40, fFullAnimAngle = 38, fDesLeanReturnFrac = 0.16, fStickLeanMult = 1, fBrakingStabilityMult = -1, fInAirSteerMult = -2.5, fWheelieBalancePoint = 10, fStoppieBalancePoint = -10, fWheelieSteerMult = -0.5, fRearBalanceMult = 60, fFrontBalanceMult = 85, fBikeGroundSideFrictionMult = 1.4, fBikeWheelGroundSideFrictionMult = 1.1, fBikeOnStandLeanAngle = -10.85, fBikeOnStandSteerAngle = 0.3, fJumpForce = 0 },
    WRTRBM = { fLeanFwdCOMMult = 0, fLeanFwdForceMult = 12.25, fLeanBakCOMMult = 0, fLeanBakForceMult = 14, fMaxBankAngle = 38, fFullAnimAngle = 38, fDesLeanReturnFrac = 0.16, fStickLeanMult = 1, fBrakingStabilityMult = -1, fInAirSteerMult = -2.5, fWheelieBalancePoint = 10, fStoppieBalancePoint = -10, fWheelieSteerMult = -0.5, fRearBalanceMult = 60, fFrontBalanceMult = 85, fBikeGroundSideFrictionMult = 1.4, fBikeWheelGroundSideFrictionMult = 1.1, fBikeOnStandLeanAngle = -10.85, fBikeOnStandSteerAngle = 0.3, fJumpForce = 0 },
}


-- Grupos (abas) do menu, na ordem em que aparecem
-- label = nome completo | short = nome curtinho da aba (cabe sem cortar)
Config.Groups = {
    { id = 'corpo',  label = 'Corpo e peso',     short = 'Corpo' },
    { id = 'motor',  label = 'Motor e câmbio',   short = 'Motor' },
    { id = 'freio',  label = 'Freio e direção',  short = 'Freio' },
    { id = 'tracao', label = 'Tração',           short = 'Tração' },
    { id = 'susp',   label = 'Suspensão',        short = 'Suspensão' },
    { id = 'dano',   label = 'Danos',            short = 'Danos' },
    { id = 'extra',  label = 'Extras',           short = 'Extras' },
    { id = 'moto',   label = 'Moto (empino)',    short = 'Moto' },
}

--[[
    CAMPOS DO HANDLING
    ---------------------------------------------------------------------
    key   = nome oficial do campo no handling.meta
    kind  = 'float' (número com vírgula) | 'int' (inteiro) | 'vec' (vetor X/Y/Z, usa "axis")
    cls   = 'CCarHandlingData' só nos campos que ficam dentro do <SubHandlingData>
            (esses não têm native: só valem pelo arquivo, no Salvar)
    min   = menor valor permitido  (TRAVA)
    max   = maior valor permitido  (TRAVA)
    step  = quanto o slider anda a cada "clique"
    unit  = texto ao lado do valor (opcional)
    def   = valor usado para um tune salvo ANTES deste campo existir (opcional, senão vira 0)
    label = nome mostrado no menu
    desc  = o que o campo É
    tip   = o que acontece quando você SOBE ou DESCE o valor

    A ordem desta lista é a mesma do XML exportado (igual ao seu handling do TOROS).
--]]
Config.Fields = {}

local function F(t)
    t.kind = t.kind or 'float'
    t.cls = t.cls or 'CHandlingData'
    t.id = t.axis and (t.key .. '_' .. t.axis) or t.key
    Config.Fields[#Config.Fields + 1] = t
end

-- ===================== CORPO E PESO =====================
F{ key = 'fMass', group = 'corpo', label = 'Peso do carro', unit = 'kg',
   min = 200, max = 22500, step = 10,
   desc = 'Massa do veículo em quilos.',
   tip = 'Mais pesado: acelera e freia pior, mas é mais firme e difícil de capotar. Mais leve: ágil, porém balança e voa mais nas batidas. Carro comum: 1200 a 2500. Depois de mudar, use "Recriar carro" para o peso pegar de verdade.' }

F{ key = 'fInitialDragCoeff', group = 'corpo', label = 'Arrasto do ar',
   min = 0, max = 90, step = 0.1,
   desc = 'Resistência do ar contra o carro (aerodinâmica).',
   tip = 'Alto: segura a velocidade final e o carro perde ritmo rápido ao soltar o acelerador. Baixo: o carro desliza mais. Normal: 5 a 15.' }

F{ key = 'fDownforceModifier', group = 'corpo', label = 'Downforce (asas)', unit = 'x',
   min = 0, max = 4.5, step = 0.05, def = 1.0,
   desc = 'Multiplica a pressão aerodinâmica que empurra o carro para o chão em alta velocidade.',
   tip = 'Alto: o carro gruda no chão nas curvas rápidas, mas só funciona em velocidade alta (em lenta não muda nada). Baixo (0): asas não empurram nada e o carro levanta voo fácil. Normal: 1. Carro de corrida: 1,5 a 2,5.' }

F{ key = 'fPercentSubmerged', group = 'corpo', label = 'Afundar na água', unit = '%',
   min = 20, max = 100, step = 1,
   desc = 'Porcentagem do carro que precisa estar dentro da água para ele afundar.',
   tip = 'Não muda nada em terra. Normal: 85.' }

F{ kind = 'vec', axis = 'x', key = 'vecCentreOfMassOffset', group = 'corpo', label = 'Centro de massa, lado (X)',
   min = -1, max = 1.5, step = 0.01,
   desc = 'Desloca o ponto onde o peso do carro está concentrado, para a direita (+) ou esquerda (-).',
   tip = 'Deixe perto de 0. Valores altos fazem o carro puxar e tombar para um lado.' }

F{ kind = 'vec', axis = 'y', key = 'vecCentreOfMassOffset', group = 'corpo', label = 'Centro de massa, frente/trás (Y)',
   min = -1, max = 1.5, step = 0.01,
   desc = 'Desloca o peso para a frente (+) ou para trás (-).',
   tip = 'Para frente: o carro tende a sair de frente nas curvas e empina menos. Para trás: traseira mais solta e empina mais ao acelerar.' }

F{ kind = 'vec', axis = 'z', key = 'vecCentreOfMassOffset', group = 'corpo', label = 'Centro de massa, altura (Z)',
   min = -1, max = 1.5, step = 0.01,
   desc = 'Sobe (+) ou desce (-) o ponto de peso do carro.',
   tip = 'Alto: capota e levanta roda com facilidade. Baixo: muito mais estável. Para carro que capota, tente negativo.' }

F{ kind = 'vec', axis = 'x', key = 'vecInertiaMultiplier', group = 'corpo', label = 'Inércia X',
   min = 0.2, max = 7.5, step = 0.05,
   desc = 'Resistência do carro a girar/inclinar em um dos eixos (em geral, balanço da frente e traseira).',
   tip = 'Alto: reage devagar, parece mais pesado. Baixo: nervoso e rápido para girar. Normal: 1.0.' }

F{ kind = 'vec', axis = 'y', key = 'vecInertiaMultiplier', group = 'corpo', label = 'Inércia Y',
   min = 0.2, max = 7.5, step = 0.05,
   desc = 'Resistência do carro a girar/inclinar em outro eixo (em geral, inclinação de lado a lado).',
   tip = 'Alto: carro mais pesado de mover. Baixo: mais ágil, porém instável. Normal: 1.0 a 2.0.' }

F{ kind = 'vec', axis = 'z', key = 'vecInertiaMultiplier', group = 'corpo', label = 'Inércia Z',
   min = 0.2, max = 7.5, step = 0.05,
   desc = 'Resistência do carro a rodar em torno de si mesmo (rodopiar).',
   tip = 'Alto: custa a rodar, mas quando roda demora para parar. Baixo: gira rápido e rodopia fácil. Normal: 1.0 a 2.0.' }

-- ===================== MOTOR E CÂMBIO =====================
F{ key = 'fDriveBiasFront', group = 'motor', label = 'Divisão de tração (frente)',
   min = 0, max = 1, step = 0.01,
   desc = 'Quanto da força do motor vai para as rodas da frente.',
   tip = '0 = só traseira. 1 = só dianteira. 0.5 = integral dividido igual. Exemplo: 0.4 = 40% na frente e 60% atrás.' }

F{ kind = 'int', key = 'nInitialDriveGears', group = 'motor', label = 'Número de marchas',
   min = 1, max = 8, step = 1,
   desc = 'Quantidade de marchas do câmbio.',
   tip = 'O limite de marchas e a transmissão são atualizados ao aplicar; não é preciso recriar o carro para solicitar o recálculo.' }

F{ key = 'fInitialDriveForce', group = 'motor', label = 'Força do motor',
   min = 0.01, max = 5, step = 0.01,
   desc = 'A força que o motor aplica nas rodas. É a aceleração do carro.',
   tip = 'Normal: 0.15 a 0.5. Acima de 1.0 é exagero: o carro empina, rabeia e pode capotar.' }

F{ key = 'fDriveInertia', group = 'motor', label = 'Resposta do motor',
   min = 0.1, max = 15, step = 0.05,
   desc = 'Rapidez com que o motor sobe de giros.',
   tip = 'Alto: sobe rápido, sensação esportiva. Baixo: lento, sensação de caminhão. Normal: 1.0.' }

F{ key = 'fClutchChangeRateScaleUpShift', group = 'motor', label = 'Velocidade de troca (subindo)',
   min = 0.5, max = 37.5, step = 0.1,
   desc = 'Rapidez da troca de marcha quando o carro passa para uma marcha mais alta.',
   tip = 'Alto: troca instantânea (câmbio esportivo). Baixo: troca lenta, o carro perde aceleração na troca. Normal: 2 a 10.' }

F{ key = 'fClutchChangeRateScaleDownShift', group = 'motor', label = 'Velocidade de troca (descendo)',
   min = 0.5, max = 37.5, step = 0.1,
   desc = 'Rapidez da troca de marcha quando o carro reduz para uma marcha mais baixa.',
   tip = 'Alto: reduz rápido ao frear ou arrancar. Baixo: reduz devagar. Normal: 2 a 10.' }

F{ key = 'fInitialDriveMaxFlatVel', group = 'motor', label = 'Velocidade nominal do câmbio', unit = 'km/h',
   min = 20, max = 900, step = 1,
   desc = 'Referência nominal do câmbio, não uma velocidade final garantida.',
   tip = 'A transmissão é recalculada ao aplicar. A velocidade alcançada também depende das relações, força do motor, arrasto e scripts externos.' }

-- ===================== FREIO E DIREÇÃO =====================
F{ key = 'fBrakeForce', group = 'freio', label = 'Força do freio',
   min = 0.05, max = 15, step = 0.05,
   desc = 'Potência dos freios.',
   tip = 'Alto: para rápido, mas pode travar as rodas e o carro empinar de bico. Baixo: precisa de mais distância para parar. Normal: 0.5 a 1.5.' }

F{ key = 'fBrakeBiasFront', group = 'freio', label = 'Divisão do freio (frente)',
   min = 0, max = 1, step = 0.01,
   desc = 'Quanto do freio atua nas rodas da frente.',
   tip = 'Mais para a frente: freada estável. Mais para trás: a traseira trava e o carro rabeia. Normal: 0.5 a 0.7.' }

F{ key = 'fHandBrakeForce', group = 'freio', label = 'Força do freio de mão',
   min = 0, max = 7.5, step = 0.05,
   desc = 'Potência do freio de mão (trava a traseira).',
   tip = 'Alto: trava a traseira na hora, ótimo para drift e cavalo de pau. Baixo: desliza pouco.' }

F{ key = 'fSteeringLock', group = 'freio', label = 'Ângulo da direção', unit = '°',
   min = 10, max = 105, step = 0.5,
   desc = 'O quanto as rodas da frente conseguem virar.',
   tip = 'Alto: faz curvas bem fechadas e ajuda no drift, mas fica nervoso em alta velocidade. Baixo: estável. Normal: 30 a 45.' }

-- ===================== TRAÇÃO =====================
F{ key = 'fTractionCurveMax', group = 'tracao', label = 'Aderência máxima',
   min = 0.5, max = 18, step = 0.01,
   desc = 'O grip máximo dos pneus no melhor momento.',
   tip = 'Alto: o carro gruda no chão e faz curva rápido. Baixo: escorrega fácil. Normal: 1.8 a 3.0.' }

F{ key = 'fTractionCurveMin', group = 'tracao', label = 'Aderência mínima',
   min = 0.5, max = 18, step = 0.01,
   desc = 'O grip que sobra quando o pneu já está escorregando.',
   tip = 'Perto da máxima: derrapa de forma suave e previsível. Bem menor: perde tudo ao derrapar. O menu corrige se ficar maior que a máxima.' }

F{ key = 'fTractionCurveLateral', group = 'tracao', label = 'Ângulo de derrapagem', unit = '°',
   min = 5, max = 52.5, step = 0.5,
   desc = 'Ângulo lateral em que o pneu entrega o grip máximo.',
   tip = 'Alto: aguenta mais ângulo antes de perder o controle, bom para drift. Baixo: carro mais travado. Normal: 12 a 25.' }

F{ key = 'fTractionSpringDeltaMax', group = 'tracao', label = 'Elasticidade da tração',
   min = 0, max = 0.5, step = 0.01,
   desc = 'Quanto o pneu pode ceder para o lado sob força de tração.',
   tip = 'Baixo: firme e preciso. Alto: mais mole e que parece prender e soltar. Normal: 0.05 a 0.2.' }

F{ key = 'fLowSpeedTractionLossMult', group = 'tracao', label = 'Patinar na arrancada',
   min = 0, max = 7.5, step = 0.05,
   desc = 'Quanto o carro perde aderência quando está saindo parado.',
   tip = '0: arranca sem patinar. Alto: queima pneu na saída, bom para carro de arrancada ou drift.' }

F{ key = 'fCamberStiffnesss', group = 'tracao', label = 'Cambagem',
   min = -1, max = 1, step = 0.05,
   desc = 'Rigidez de cambagem dos pneus.',
   tip = 'Deixe em 0 se não souber. Valores diferentes de 0 podem fazer o carro andar meio de lado.' }

F{ key = 'fTractionBiasFront', group = 'tracao', label = 'Aderência frente x trás',
   min = 0.1, max = 0.9, step = 0.01,
   desc = 'Divide o grip entre eixo dianteiro e traseiro.',
   tip = '0.5: igual. Maior: a frente gruda mais e a traseira solta (rabeia). Menor: a traseira gruda mais e o carro sai de frente.' }

F{ key = 'fTractionLossMult', group = 'tracao', label = 'Perda em piso ruim',
   min = 0, max = 7.5, step = 0.05,
   desc = 'Quanto de aderência o carro perde em terra, grama, areia e piso molhado.',
   tip = '0: não perde. Alto: escorrega muito fora do asfalto. Normal: 1.0 ou menos.' }

-- ===================== SUSPENSÃO =====================
F{ key = 'fSuspensionForce', group = 'susp', label = 'Dureza da mola',
   min = 0.3, max = 15, step = 0.05,
   desc = 'Força da mola da suspensão.',
   tip = 'Alto: suspensão dura, o carro quica em buraco. Baixo: mole, pode encostar o chassi no chão. Normal: 1.0 a 3.0.' }

F{ key = 'fSuspensionCompDamp', group = 'susp', label = 'Amortecedor (compressão)',
   min = 0.1, max = 12, step = 0.05,
   desc = 'Controla o quanto a suspensão resiste ao ser comprimida.',
   tip = 'Alto: seca e firme. Baixo: mole. Mantenha menor que o amortecedor de retorno.' }

F{ key = 'fSuspensionReboundDamp', group = 'susp', label = 'Amortecedor (retorno)',
   min = 0.1, max = 15, step = 0.05,
   desc = 'Controla a velocidade com que a suspensão volta ao lugar.',
   tip = 'Alto: volta devagar e segura o carro. Baixo: quica várias vezes depois de um buraco.' }

F{ key = 'fSuspensionUpperLimit', group = 'susp', label = 'Curso para cima',
   min = 0.02, max = 0.9, step = 0.01,
   desc = 'Quanto a roda pode subir em relação ao repouso.',
   tip = 'Alto: absorve buracos e lombadas. Baixo: mais firme, mas bate seco.' }

F{ key = 'fSuspensionLowerLimit', group = 'susp', label = 'Curso para baixo',
   min = -0.9, max = -0.02, step = 0.01,
   desc = 'Quanto a roda pode descer em relação ao repouso (sempre negativo).',
   tip = 'Mais negativo: a roda desce mais, o carro fica alto e fácil de tombar. Perto de 0: carro baixo e firme.' }

F{ key = 'fSuspensionRaise', group = 'susp', label = 'Altura do carro', unit = 'm',
   min = -0.3, max = 0.45, step = 0.005,
   desc = 'Sobe (+) ou abaixa (-) a carroceria inteira.',
   tip = 'Rebaixar melhora a estabilidade. Subir serve para off-road. Valores extremos fazem a roda entrar na lataria.' }

F{ key = 'fSuspensionBiasFront', group = 'susp', label = 'Suspensão frente x trás',
   min = 0.1, max = 0.9, step = 0.01,
   desc = 'Divide a dureza da suspensão entre frente e traseira.',
   tip = '0.5: igual. Maior: frente mais dura. Menor: traseira mais dura.' }

F{ key = 'fAntiRollBarForce', group = 'susp', label = 'Barra estabilizadora',
   min = 0, max = 15, step = 0.05,
   desc = 'Reduz o quanto a carroceria inclina nas curvas.',
   tip = 'Alto: quase não inclina, mas pode levantar a roda interna. 0: desativa e o carro balança bastante.' }

F{ key = 'fAntiRollBarBiasFront', group = 'susp', label = 'Barra estab. frente x trás',
   min = 0, max = 1, step = 0.05,
   desc = 'Quanto da barra estabilizadora atua na frente.',
   tip = 'Mais na frente: tende a sair de frente na curva. Mais atrás: traseira mais solta.' }

F{ key = 'fRollCentreHeightFront', group = 'susp', label = 'Centro de rolagem (frente)',
   min = -0.3, max = 0.9, step = 0.01,
   desc = 'Altura do ponto em volta do qual a carroceria inclina, no eixo da frente.',
   tip = 'Alto: inclina menos. Baixo: inclina mais. Normal: 0.1 a 0.3.' }

F{ key = 'fRollCentreHeightRear', group = 'susp', label = 'Centro de rolagem (trás)',
   min = -0.3, max = 0.9, step = 0.01,
   desc = 'Altura do ponto em volta do qual a carroceria inclina, no eixo traseiro.',
   tip = 'Alto: inclina menos. Baixo: inclina mais. Normal: 0.1 a 0.3.' }

-- ===================== DANOS =====================
F{ key = 'fCollisionDamageMult', group = 'dano', label = 'Dano de colisão',
   min = 0, max = 15, step = 0.1,
   desc = 'Multiplicador do dano que o carro sofre ao bater.',
   tip = '0: não sofre dano nas batidas. 1.0: normal. Alto: quebra fácil.' }

F{ key = 'fWeaponDamageMult', group = 'dano', label = 'Dano de tiro',
   min = 0, max = 15, step = 0.1,
   desc = 'Multiplicador do dano que o carro sofre com armas.',
   tip = '0: imune a tiros (se o servidor não usar outro sistema). Alto: derrete com poucos tiros.' }

F{ key = 'fDeformationDamageMult', group = 'dano', label = 'Amassado visual',
   min = 0, max = 15, step = 0.1,
   desc = 'Multiplicador de quanto a lataria amassa.',
   tip = '0: a lataria não amassa. Alto: amassa com qualquer batida.' }

F{ key = 'fEngineDamageMult', group = 'dano', label = 'Dano no motor',
   min = 0, max = 15, step = 0.1,
   desc = 'Multiplicador do dano que o motor sofre.',
   tip = 'Alto: o motor fumega e morre rápido. 0: motor praticamente indestrutível.' }

-- ===================== EXTRAS =====================
F{ key = 'fPetrolTankVolume', group = 'extra', label = 'Tanque de combustível', unit = 'L',
   min = 1, max = 750, step = 1,
   desc = 'Capacidade do tanque.',
   tip = 'Se o servidor usa um sistema de combustível próprio, ele pode ignorar este valor.' }

F{ key = 'fOilVolume', group = 'extra', label = 'Volume de óleo', unit = 'L',
   min = 0, max = 150, step = 0.5,
   desc = 'Quantidade de óleo do motor.',
   tip = 'Quase nunca muda a experiência de jogo. Normal: 5 a 10.' }

F{ key = 'fSeatOffsetDistX', group = 'extra', label = 'Posição do banco, lado',
   min = -1, max = 1, step = 0.01,
   desc = 'Desloca o jogador para a direita ou esquerda dentro do carro.',
   tip = 'Use para ajustar o motorista no meio do banco.' }

F{ key = 'fSeatOffsetDistY', group = 'extra', label = 'Posição do banco, frente/trás',
   min = -1, max = 1, step = 0.01,
   desc = 'Desloca o jogador para a frente ou para trás dentro do carro.',
   tip = 'Útil quando a cabeça do motorista atravessa o teto ou o volante.' }

F{ key = 'fSeatOffsetDistZ', group = 'extra', label = 'Posição do banco, altura',
   min = -1, max = 1, step = 0.01,
   desc = 'Sobe ou desce o jogador dentro do carro.',
   tip = 'Útil para carros baixos em que a cabeça passa do teto.' }

F{ kind = 'int', key = 'nMonetaryValue', group = 'extra', label = 'Valor do carro', unit = '$',
   min = 0, max = 10000000, step = 100,
   desc = 'Valor de mercado interno do veículo.',
   tip = 'Normalmente não muda a direção do carro. Pode afetar seguro/venda em alguns scripts.' }

-- ===================== CCarHandlingData (dentro do SubHandlingData) =====================
-- Estes três ficam no <SubHandlingData> do handling.meta, não no bloco principal, e o jogo
-- NÃO deixa lê-los nem aplicá-los ao vivo (as natives só aceitam "CHandlingData"). Por isso
-- só entram no carro pelo arquivo: clique em Salvar e reinicie o FULLMEC (ou respawne o carro).

F{ key = 'fBackEndPopUpCarImpulseMult', group = 'extra', cls = 'CCarHandlingData', label = 'Impulso do traseiro (carro)', unit = 'x',
   min = 0, max = 7.5, step = 0.01, def = 0.1,
   desc = 'Força com que a traseira do carro é jogada para cima (usado pela hidráulica e por carros de manobra).',
   tip = 'Alto: a traseira salta com mais força. Baixo: quase não levanta. Normal: 0,1. Só vale pelo arquivo: Salvar + restart FULLMEC (ou respawn do carro).' }

F{ key = 'fBackEndPopUpBuildingImpulseMult', group = 'extra', cls = 'CCarHandlingData', label = 'Impulso do traseiro (batida)', unit = 'x',
   min = 0, max = 7.5, step = 0.01, def = 0.03,
   desc = 'Força do impulso da traseira quando ela bate em parede ou obstáculo.',
   tip = 'Alto: o carro pula mais ao bater de ré ou de traseira. Normal: 0,03. Só vale pelo arquivo: Salvar + restart FULLMEC (ou respawn do carro).' }

F{ key = 'fBackEndPopUpMaxDeltaSpeed', group = 'extra', cls = 'CCarHandlingData', label = 'Salto máximo do traseiro', unit = 'm/s',
   min = 0, max = 15, step = 0.01, def = 0.6,
   desc = 'Limite de velocidade que o impulso da traseira pode acrescentar de uma vez.',
   tip = 'Alto: o salto pode ser mais violento. Baixo: fica limitado. Normal: 0,6. Só vale pelo arquivo: Salvar + restart FULLMEC (ou respawn do carro).' }

-- ===================== CBikeHandlingData (aba Moto) =====================
-- É aqui que mora o empinar da moto. Estes campos ficam no <SubHandlingData> da moto, dentro
-- do <Item type="CBikeHandlingData">, e o jogo NÃO expõe nenhum deles para script (as natives
-- de handling só aceitam "CHandlingData"). Então: mexa, clique em Salvar e reinicie o FULLMEC
-- (ou faça a moto nascer de novo). A aba Moto só aparece quando você está numa moto.

F{ key = 'fWheelieBalancePoint', group = 'moto', cls = 'CBikeHandlingData', label = 'Empinar (força do empino)', unit = 'x',
   min = -30, max = 90, step = 0.5, def = 10,
   desc = 'Quanto a moto quer levantar a roda de trás quando você acelera. É O ajuste do empino.',
   tip = 'Para cima: a roda levanta com pouco acelerador e segura o empino por mais tempo. Para baixo (e negativo): a moto gruda as duas rodas no chão. No GTA: Sanchez e Batiti = 10, esportiva (Akuma) = 8, BMX = 8, moto de trilha de pack = 30. Só vale pelo arquivo: Salvar + restart FULLMEC (ou respawn da moto).' }

F{ key = 'fStoppieBalancePoint', group = 'moto', cls = 'CBikeHandlingData', label = 'Cabrear (roda da frente)', unit = 'x',
   min = -60, max = 45, step = 0.5, def = -10,
   desc = 'O contrário do empino: quanto a moto levanta a roda da frente quando você freia forte.',
   tip = 'Mais para baixo (negativo): cabreia fácil. Mais para cima: freia colada. No GTA: quase toda moto é -10 (BMX -10, Fixter -2). Só vale pelo arquivo: Salvar + restart FULLMEC (ou respawn da moto).' }

F{ key = 'fWheelieSteerMult', group = 'moto', cls = 'CBikeHandlingData', label = 'Estero enquanto empina', unit = 'x',
   min = -60, max = 45, step = 0.1, def = -0.5,
   desc = 'Força que o estero faz a moto girar quando está só na roda de trás.',
   tip = 'Em módulo alto: dá para pilotar o empino com o estero, faz círculo. Perto de 0: empinada fica reta e sem controle. No GTA: -0,5 na moto toda (a MOTOBM de pack usa -27). Só vale pelo arquivo: Salvar + restart FULLMEC (ou respawn da moto).' }

F{ key = 'fLeanBakForceMult', group = 'moto', cls = 'CBikeHandlingData', label = 'Força para trás (empino)', unit = 'x',
   min = 0, max = 90, step = 0.25, def = 13.5,
   desc = 'Força que joga a moto para trás (mesma direção do empino).',
   tip = 'Alto: a moto anda mais para trás em aceleração e salto. Baixo: fica plantada. Normal: 13,5. Só vale pelo arquivo: Salvar + restart FULLMEC (ou respawn da moto).' }

F{ key = 'fLeanFwdForceMult', group = 'moto', cls = 'CBikeHandlingData', label = 'Força para frente (cabrita)', unit = 'x',
   min = 0, max = 90, step = 0.25, def = 12,
   desc = 'Força que joga a moto para frente (freada, subida, pouso).',
   tip = 'Alto: a frente afunda e a traseira levanta com facilidade. Baixo: pouso estável. No GTA: 12 (Sanchez), 12,25 (Batiti), 28,5 (BMX). Só vale pelo arquivo: Salvar + restart FULLMEC (ou respawn da moto).' }

F{ key = 'fLeanBakCOMMult', group = 'moto', cls = 'CBikeHandlingData', label = 'Centro de massa para trás', unit = 'x',
   min = -5, max = 7.5, step = 0.05, def = 0,
   desc = 'Desloca o centro de massa para trás, o que ajuda o empino a acontecer.',
   tip = 'Positivo: empina com menos acelerador. Negativo: o peso fica na frente. Normal: 0. Só vale pelo arquivo: Salvar + restart FULLMEC (ou respawn da moto).' }

F{ key = 'fLeanFwdCOMMult', group = 'moto', cls = 'CBikeHandlingData', label = 'Centro de massa para frente', unit = 'x',
   min = -5, max = 7.5, step = 0.05, def = 0,
   desc = 'Desloca o centro de massa para a frente da moto.',
   tip = 'Positivo: a frente puxa para baixo (menos empino, mais cabrita). Normal: 0. Só vale pelo arquivo: Salvar + restart FULLMEC (ou respawn da moto).' }

F{ key = 'fRearBalanceMult', group = 'moto', cls = 'CBikeHandlingData', label = 'Equilíbrio da traseira', unit = 'x',
   min = 0, max = 450, step = 1, def = 60,
   desc = 'Força que a moto usa para voltar a ficar apoiada na traseira.',
   tip = 'Alto: a roda de trás volta ao chão rápido (empino curto). Baixo: a roda fica levantando. No GTA: 60 (Sanchez), 200 (BMX), 25 (Faggio). Só vale pelo arquivo: Salvar + restart FULLMEC (ou respawn da moto).' }

F{ key = 'fFrontBalanceMult', group = 'moto', cls = 'CBikeHandlingData', label = 'Equilíbrio da frente', unit = 'x',
   min = 0, max = 450, step = 1, def = 85,
   desc = 'Força que a moto usa para apoiar a roda da frente de novo.',
   tip = 'Alto: a frente desce rápido (acaba a empinada). Baixo: a frente demora a voltar. No GTA: 85 (Sanchez), 145 (BMX). Só vale pelo arquivo: Salvar + restart FULLMEC (ou respawn da moto).' }

F{ key = 'fMaxBankAngle', group = 'moto', cls = 'CBikeHandlingData', label = 'Inclinação máxima na curva', unit = '°',
   min = 0, max = 135, step = 0.5, def = 40,
   desc = 'Até quantos graus a moto encosta no chão na curva.',
   tip = 'Alto: curva fechada, joelho no asfalto. Baixo: a moto levanta a roda interna e escapa. No GTA: 40 (Sanchez), 38 (Batiti), 20 (BMX), 10 (Cruiser). Só vale pelo arquivo: Salvar + restart FULLMEC (ou respawn da moto).' }

F{ key = 'fFullAnimAngle', group = 'moto', cls = 'CBikeHandlingData', label = 'Inclinação do corpo do piloto', unit = '°',
   min = 0, max = 135, step = 0.5, def = 38,
   desc = 'A partir de quantos graus o piloto começa a se jogar para o lado (só animação).',
   tip = 'Baixo: o piloto inclina o corpo cedo demais. Alto: parece que está colado na moto. No GTA: 38 na quase todas (BMX 28, Fixter 45, 0 nas quadriciclos). Só vale pelo arquivo: Salvar + restart FULLMEC (ou respawn da moto).' }

F{ key = 'fStickLeanMult', group = 'moto', cls = 'CBikeHandlingData', label = 'Inclinar com o acelerador', unit = 'x',
   min = 0, max = 15, step = 0.05, def = 1,
   desc = 'Quanto a moto inclina sozinha quando você abre ou fecha o acelerador.',
   tip = 'Alto: dá para fazer curva só com o pulo do acelerador. Baixo: só estero. Normal: 1. Só vale pelo arquivo: Salvar + restart FULLMEC (ou respawn da moto).' }

F{ key = 'fDesLeanReturnFrac', group = 'moto', cls = 'CBikeHandlingData', label = 'Volta para reta', unit = 'x',
   min = 0, max = 1, step = 0.01, def = 0.1,
   desc = 'Velocidade com que a moto volta a ficar em pé quando você solta o estero.',
   tip = 'Alto: endireita rápido (nervosa). Baixo: continua deitada (vira mais sozinha). No GTA: 0,1 (Sanchez) a 0,35. Só vale pelo arquivo: Salvar + restart FULLMEC (ou respawn da moto).' }

F{ key = 'fInAirSteerMult', group = 'moto', cls = 'CBikeHandlingData', label = 'Estero no ar', unit = 'x',
   min = -20, max = 7.5, step = 0.1, def = -2.5,
   desc = 'Quanto você consegue girar a moto no meio do salto.',
   tip = 'Em módulo alto: gira no ar para aterressar na direção. Baixo: voa reto. No GTA: -2,5 na maioria (BMX -9, Fixter -5,5). Só vale pelo arquivo: Salvar + restart FULLMEC (ou respawn da moto).' }

F{ key = 'fBrakingStabilityMult', group = 'moto', cls = 'CBikeHandlingData', label = 'Estabilidade frenando', unit = 'x',
   min = -20, max = 30, step = 0.1, def = -1.5,
   desc = 'O que a moto faz com a roda traseira quando você freia forte.',
   tip = 'Negativo: a traseira levanta/escapa ao frear. Positivo: fica plantada. No GTA: -1 a -1,5 (BMX e Cruiser -8, quadriciclo 0). Só vale pelo arquivo: Salvar + restart FULLMEC (ou respawn da moto).' }

F{ key = 'fBikeGroundSideFrictionMult', group = 'moto', cls = 'CBikeHandlingData', label = 'Atrito quando cai de lado', unit = 'x',
   min = 0, max = 15, step = 0.05, def = 1.4,
   desc = 'Atrito da moto batendo no chão de lado (quando você cai).',
   tip = 'Alto: a moto para na hora e o piloto voa. Baixo: desliza longe. Normal: 1,4. Só vale pelo arquivo: Salvar + restart FULLMEC (ou respawn da moto).' }

F{ key = 'fBikeWheelGroundSideFrictionMult', group = 'moto', cls = 'CBikeHandlingData', label = 'Atrito da roda no chão', unit = 'x',
   min = 0, max = 15, step = 0.05, def = 1.1,
   desc = 'Atrito lateral da roda quando ela raspa o chão na queda.',
   tip = 'Alto: a roda agarra e a moto capota. Baixo: escorrega. Normal: 1,1. Só vale pelo arquivo: Salvar + restart FULLMEC (ou respawn da moto).' }

F{ key = 'fJumpForce', group = 'moto', cls = 'CBikeHandlingData', label = 'Força do salto (pulo)', unit = 'x',
   min = 0, max = 15, step = 0.1, def = 0,
   desc = 'Força extra que a moto ganha ao sair de uma rampa/lombada.',
   tip = 'Alto: salta muito. No GTA: 0 na quase todas, 4 na BMX, 3,2 na Scorcher. Só vale pelo arquivo: Salvar + restart FULLMEC (ou respawn da moto).' }

F{ key = 'fBikeOnStandLeanAngle', group = 'moto', cls = 'CBikeHandlingData', label = 'Inclinação com ela parada', unit = '°',
   min = -60, max = 90, step = 0.5, def = -15,
   desc = 'O quanto a moto fica inclinada quando está desligada no pé de apoio.',
   tip = 'Só visual: muda o ângulo dela estacionada. Normal: -15. Só vale pelo arquivo: Salvar + restart FULLMEC (ou respawn da moto).' }

F{ key = 'fBikeOnStandSteerAngle', group = 'moto', cls = 'CBikeHandlingData', label = 'Estero com ela parada', unit = 'x',
   min = 0, max = 3, step = 0.05, def = 0.3,
   desc = 'Ângulo do guidão quando a moto está desligada.',
   tip = 'Só visual. No GTA: 0,3 (0,45 na Policeb e na Bagger). Só vale pelo arquivo: Salvar + restart FULLMEC (ou respawn da moto).' }
