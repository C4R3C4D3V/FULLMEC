-- FULLMEC - server
-- Cuida de: permissão, salvar tunes em saves.json (por modelo de carro), SUBSTITUIR a handling
-- original que veio junto com o carro (guardando o original em BACKUP_HANDLING), exportar XML
-- e sincronizar com os clients.
-- O servidor NUNCA confia no que o menu manda: todo valor é validado e preso entre min e max do config.lua.

local RES = GetCurrentResourceName()
local saves = {}   -- [hash do modelo] = { name, values, flags, by, at, source }
local ensureVehicleHandlingBackup
local vehicleHandlingBackupPath
local findHandlingItem -- pre-declarada: loadSaves() roda antes da definicao real (linha ~1140)

-- Definidas mais abaixo (junto da verificação de montagem), mas chamadas pelo Salvar e pelo
-- "fullmec_force" e "persistir", que vêm antes no arquivo.
local mountLater
-- A limpeza de duplicata é chamada pela forcePass (boot, Salvar, fullmec_persistir) e só
-- pode existir depois dos utilitários de arquivo, que vêm bem mais embaixo no arquivo.
local dedupePass
-- Os três payloads que o client precisa para mostrar nome de spawn e casar tune por handling.
-- São chamados pela forcePass e pelo Salvar, muito antes de estarem definidos.
local savesPayload, byHandlingPayload, spawnOf

-- A pasta precisa existir dentro do resource: o FiveM não cria diretório nenhum ao gravar.
-- BACKUPS é a pasta de hoje; BACKUP_HANDLING era o nome antigo e ainda é lida (e migrada).
local BACKUP_DIR = (type(Config.BackupFolder) == 'string' and Config.BackupFolder ~= '')
    and Config.BackupFolder or 'BACKUPS'
local OLD_BACKUP_DIR = 'BACKUP_HANDLING'

-- ---------------------------------------------------------------- permissão (standalone)
-- Donos: Config.OwnerIds (IDs de servidor, fixos).
-- Liberados: data/perms.json, cadastrados pela aba "Acesso" e guardados por identificador.
-- Nada aqui depende de QBCore, ESX, ACE, grupo, banco ou de outro resource.

local PERMS_FILE = 'data/perms.json'
local MAX_USERS = 200
local perms = { users = {} }   -- { users = { { key, name, ids = {...}, by, at } } }

-- Aceita 'steam:1100001...', 'license:...', 'fivem:...' e o SteamID64 puro (76561198...),
-- que é convertido para o formato que o FiveM usa no identificador.
local function normalizeIdentifier(id)
    id = tostring(id or ''):gsub('%s+', '')
    if id == '' then return '' end

    if id:match('^%d+$') and #id >= 16 then
        local n = tonumber(id)
        local i = n and math.tointeger(n)
        if i then return ('steam:%x'):format(i) end
    end

    return id:lower()
end

local function idList(value)
    local out = {}
    if type(value) ~= 'table' then return out end
    for _, id in ipairs(value) do
        local n = normalizeIdentifier(id)
        if n ~= '' then out[#out + 1] = n end
    end
    return out
end

local function isOwner(src)
    local key = tostring(math.floor(tonumber(src) or -1))
    for _, id in ipairs(Config.OwnerIds or {}) do
        if tostring(math.floor(tonumber(id) or -1)) == key then return true end
    end
    return false
end

-- Identificadores sem 'ip:': IP é compartilhado e muda, e liberaria toda a casa do jogador.
local function playerIdents(src)
    local out = {}
    for _, id in ipairs(idList(GetPlayerIdentifiers(src) or {})) do
        if id:sub(1, 3) ~= 'ip:' then out[#out + 1] = id end
    end
    return out
end

local function matchesEntry(entry, idents)
    for _, want in ipairs(entry.ids or {}) do
        for _, have in ipairs(idents) do
            if want == have then return true end
        end
    end
    return false
end

local function findEntryByIdentities(idents)
    for _, entry in ipairs(perms.users) do
        if matchesEntry(entry, idents) then return entry end
    end
end

local function findEntry(key)
    for i, entry in ipairs(perms.users) do
        if entry.key == key then return entry, i end
    end
end

-- Chave estável da entrada: prefere license, que é o identificador que todo jogador tem.
local function entryKey(ids)
    local prio = { 'license:', 'license2:', 'steam:', 'discord:', 'fivem:', 'live:', 'xbl:' }
    for _, prefix in ipairs(prio) do
        for _, id in ipairs(ids) do
            if id:sub(1, #prefix) == prefix then return id end
        end
    end
    return ids[1] or ''
end

-- ---------------------------------------------------------------- nível de admin (QBCore / ACE)

-- Tira pontuação/espaço/_ e joga em minúscula: 'admin-nivel-1', 'Admin Nivel 1' e
-- 'adminnivel1' viram a mesma chave. É assim que o FULLMEC aceita as grafias que o staff
-- usa sem precisar saber qual delas está escrita no banco.
local function normLevel(s)
    return tostring(s or ''):lower():gsub('[^%w]', '')
end

local RANK_ALIAS = {}     -- grafia normalizada -> rank (1 = mais alto)
local RANK_LABEL = {}     -- rank -> nome bonito
local RANK_NAMES = {}     -- rank -> nomes reais para testar no HasPermission
local RANK_ACE = {}       -- rank -> permissões ACE para testar
local MIN_USE, MIN_MANAGE = 5, 2

local function registerLevels()
    RANK_ALIAS, RANK_LABEL, RANK_NAMES, RANK_ACE = {}, {}, {}, {}
    MIN_USE = math.floor(tonumber(Config.MinRankToUse) or 5)
    MIN_MANAGE = math.floor(tonumber(Config.MinRankToManage) or MIN_USE)

    local words = Config.AdminLevelWords or { 'admin', 'staff', 'helper', 'nivel', 'nv', 'level', 'lvl', 'rank', 'grade', 'grau' }

    for _, r in ipairs(Config.AdminRanks or {}) do
        local rank = math.floor(tonumber(r.rank) or -1)
        if rank >= 0 then
            RANK_LABEL[rank] = r.label or r.name or ('nível ' .. rank)
            RANK_NAMES[rank] = RANK_NAMES[rank] or {}
            RANK_ACE[rank] = RANK_ACE[rank] or {}

            local function addName(nm)
                local k = normLevel(nm)
                if k == '' then return end
                if not RANK_ALIAS[k] then RANK_ALIAS[k] = rank end
                RANK_NAMES[rank][#RANK_NAMES[rank] + 1] = tostring(nm)
            end

            addName(r.name)
            for _, w in ipairs(words) do
                addName(w .. rank)
                addName(w .. 'nv' .. rank)
                addName(w .. 'nivel' .. rank)
                addName(w .. '_nv_' .. rank)
                addName(w .. '_nivel_' .. rank)
                addName(w .. '-nv-' .. rank)
                addName(w .. '-nivel-' .. rank)
            end

            -- as grafias que valem a pena perguntar ao ACE (a lista é curta de propósito:
            -- IsPlayerAceAllowed roda até o primeiro sim, e o resultado fica em cache)
            local ace = {}
            for _, g in ipairs({
                'adminnv' .. rank, 'admin-nivel-' .. rank, 'adminnivel' .. rank,
                'admin_nivel_' .. rank, 'admin' .. rank, 'nv' .. rank,
                'nivel' .. rank, 'level' .. rank, 'rank' .. rank,
            }) do
                if not ace[g] then ace[g] = true RANK_ACE[rank][#RANK_ACE[rank] + 1] = g end
            end
        end
    end

    for k, v in pairs(Config.AdminRankAliases or {}) do
        local rank = math.floor(tonumber(v) or -1)
        if rank >= 0 then
            local n = normLevel(k)
            if n ~= '' then
                RANK_ALIAS[n] = rank
                RANK_NAMES[rank] = RANK_NAMES[rank] or {}
                RANK_NAMES[rank][#RANK_NAMES[rank] + 1] = tostring(k)
            end
        end
    end
end

local function rankForString(s)
    local rank = RANK_ALIAS[normLevel(s)]
    if rank and rank >= 0 then return rank end
    return nil
end

local function labelOf(rank)
    if rank == nil then return 'nenhum' end
    return RANK_LABEL[rank] or ('nível ' .. tostring(rank))
end

local qbCore = nil
local qbCoreAt = 0
local function coreObject()
    if qbCore then return qbCore end
    -- só segura a nova tentativa depois de uma tentativa REAL falhar (qbCoreAt = 0 é o
    -- estado inicial: sem isto, o nível de admin ficava cego nos primeiros 30 s do servidor)
    if qbCoreAt ~= 0 and GetGameTimer() - qbCoreAt < 30000 then return nil end
    qbCoreAt = GetGameTimer()
    if GetResourceState('qb-core') ~= 'started' then return nil end
    local ok, obj = pcall(function() return exports['qb-core']:GetCoreObject() end)
    if ok and type(obj) == 'table' and obj.Functions then qbCore = obj end
    return qbCore
end

-- Lista de níveis do jogador como o QBCore guarda (nil quando não há QBCore no servidor).
local function playerLevels(src)
    local QB = coreObject()
    if not QB or not QB.Functions then return nil end

    local ok, res = pcall(function()
        local out = {}
        local P = QB.Functions.GetPlayer and QB.Functions.GetPlayer(src)
        local perms = P and P.PlayerData and P.PlayerData.permissions
        if type(perms) == 'table' then
            for _, v in ipairs(perms) do
                local s = tostring(v)
                if s ~= '' then out[#out + 1] = s end
            end
        end
        return out
    end)

    if ok and type(res) == 'table' and #res > 0 then return res end

    -- QBCore mais novo que só expõe HasPermission: testa os nomes reais de cada nível.
    if QB.Functions.HasPermission then
        local out = {}
        for _, r in ipairs(Config.AdminRanks or {}) do
            for _, name in ipairs(RANK_NAMES[r.rank] or {}) do
                local ok2, yes = pcall(QB.Functions.HasPermission, src, name)
                if ok2 and yes then
                    out[#out + 1] = name
                    break
                end
            end
        end
        return out
    end

    return {}
end

-- ACE é o que o FiveM realmente sabe sobre "esse jogador é admin". Primeiro os níveis
-- (começando pelo 1, o mais alto), depois as permissões genéricas do FULLMEC — que liberam
-- o editor por si só, mas nunca a gerência.
local function aceRank(src)
    if not IsPlayerAceAllowed then return nil end
    for _, r in ipairs(Config.AdminRanks or {}) do
        local rank = math.floor(tonumber(r.rank) or -1)
        for _, perm in ipairs(RANK_ACE[rank] or {}) do
            local ok, yes = pcall(IsPlayerAceAllowed, src, perm)
            if ok and yes then return rank, 'ACE ' .. perm end
        end
    end
    for _, perm in ipairs(Config.AcePermissions or {}) do
        local ok, yes = pcall(IsPlayerAceAllowed, src, perm)
        if ok and yes then return MIN_USE, 'ACE ' .. perm, false end
    end
    return nil
end

local permCache = {}

-- ok (já com o corte do MinRankToUse), como entrou, rank, pode gerenciar
local function checkPerm(src)
    if isOwner(src) then return true, 'dono (ID ' .. tostring(src) .. ')', 1, true end

    local idents = playerIdents(src)
    if #idents > 0 and findEntryByIdentities(idents) then
        return true, 'lista da aba Acesso', MIN_USE, false
    end

    if Config.UseAdminLevels ~= false then
        local rank, via, manage = aceRank(src)
        if rank then
            if manage == nil then manage = rank <= MIN_MANAGE end
            if rank <= MIN_USE then return true, via, rank, manage end
        end

        local best
        for _, lvl in ipairs(playerLevels(src) or {}) do
            local r = rankForString(lvl)
            if r and (not best or r < best) then best = r end
        end
        if best and best <= MIN_USE then
            return true, 'nível ' .. labelOf(best) .. ' (' .. tostring(best) .. ')', best, best <= MIN_MANAGE
        end
    end

    return false
end

local function permOf(src)
    if not Config.UsePermissions then return { ok = true, via = 'permissões desligadas', rank = 1, manage = true } end
    if src == 0 then return { ok = true, via = 'console', rank = 1, manage = true } end

    local ms = math.floor(tonumber(Config.AdminCacheMs) or 5000)
    local c = ms > 0 and permCache[src] or nil
    if c and GetGameTimer() - c.at < ms then return c end

    local ok, via, rank, manage = checkPerm(src)
    local res = { ok = ok, via = via, rank = rank, manage = manage, at = GetGameTimer() }
    if ms > 0 then permCache[src] = res end
    return res
end

local function hasPerm(src)
    return permOf(src).ok == true
end

-- gerência = aba Acesso e gravar vehicles.meta / carcols.meta
local function canManage(src)
    local p = permOf(src)
    return p.ok == true and p.manage == true
end

-- 'adminnv1(DONO) adminnv2(DIRETOR) ...' — a escada escrita de um jeito que o staff reconhece
local function escadaText()
    local t = {}
    for _, r in ipairs(Config.AdminRanks or {}) do
        t[#t + 1] = ('adminnv%d(%s)'):format(r.rank, r.label or r.name)
    end
    return table.concat(t, ' ')
end

-- Motivo curto para a mensagem de "você não tem permissão" ensinar o caminho.
local function permHint()
    return ('donos: ID %s | escada: %s | entra até o nível %d, gerencia até o %d | ou ACE %s')
        :format(table.concat(Config.OwnerIds or {}, '/'),
            escadaText(),
            MIN_USE, MIN_MANAGE,
            (Config.AcePermissions and Config.AcePermissions[1]) or 'command.fullmec')
end

local function loadPerms()
    local raw = LoadResourceFile(RES, PERMS_FILE)
    if raw and raw ~= '' then
        local ok, data = pcall(json.decode, raw)
        if ok and type(data) == 'table' and type(data.users) == 'table' then
            perms = data
        end
    end

    -- o arquivo pode ser editado à mão: descarta entrada quebrada para o menu nunca receber lixo
    local clean = {}
    for _, entry in ipairs(perms.users) do
        if type(entry) == 'table' then
            local ids = idList(entry.ids)
            if #ids > 0 then
                clean[#clean + 1] = {
                    key = type(entry.key) == 'string' and entry.key or entryKey(ids),
                    name = type(entry.name) == 'string' and entry.name:sub(1, 40) or ids[1],
                    ids = ids,
                    by = type(entry.by) == 'string' and entry.by:sub(1, 40) or nil,
                    at = type(entry.at) == 'string' and entry.at or nil,
                }
            end
        end
    end
    perms = { users = clean }
end

local function persistPerms()
    SaveResourceFile(RES, PERMS_FILE, json.encode(perms, { indent = true }), -1)
end

local function onlineSourceOf(idents)
    for _, raw in ipairs(GetPlayers()) do
        local src = math.floor(tonumber(raw) or -1)
        if src >= 0 then
            local have = playerIdents(src)
            for _, want in ipairs(idents) do
                for _, id in ipairs(have) do
                    if want == id then return src end
                end
            end
        end
    end
    return nil
end

local function accessPayload()
    local list = {}

    -- Uma passada só em GetPlayerIdentifiers. Chamar onlineSourceOf() por entrada
    -- varreria a lista de jogadores uma vez para cada liberado (até 200x).
    local online, connected = {}, {}
    for _, raw in ipairs(GetPlayers()) do
        local src = math.floor(tonumber(raw) or -1)
        if src >= 0 then
            connected[src] = true
            for _, id in ipairs(playerIdents(src)) do online[id] = src end
        end
    end

    local function isOnline(ids)
        for _, id in ipairs(ids) do
            if online[id] then return true end
        end
        return false
    end

    for _, id in ipairs(Config.OwnerIds or {}) do
        local n = math.floor(tonumber(id) or -1)
        if n >= 0 then
            list[#list + 1] = {
                key = 'owner:' .. n,
                kind = 'owner',
                name = 'ID ' .. n,
                ids = {},
                online = connected[n] == true,
            }
        end
    end

    for _, entry in ipairs(perms.users) do
        list[#list + 1] = {
            key = entry.key,
            kind = 'user',
            name = entry.name,
            ids = entry.ids,
            by = entry.by,
            at = entry.at,
            online = isOnline(entry.ids),
        }
    end

    return list
end

-- Aceita ID de servidor (jogador online), identificador (license:/steam:/discord:/fivem:)
-- ou SteamID64 puro. Devolve { name, ids } ou nil + motivo.
local function resolveTarget(input)
    input = tostring(input or ''):gsub('^%s+', ''):gsub('%s+$', '')
    if input == '' then return nil, 'digite um ID ou um identificador.' end

    local digitsOnly = input:match('^%d+$') ~= nil
    local steam64 = digitsOnly and #input >= 16

    if digitsOnly and not steam64 then
        local src = math.floor(tonumber(input) or -1)
        local name = src >= 0 and GetPlayerName(src) or nil
        if not name then
            return nil, ('o ID %s não está online. Para quem está offline, cadastre o identificador (license:... ou steam:...).'):format(input)
        end
        local ids = playerIdents(src)
        if #ids == 0 then return nil, 'não consegui ler os identificadores desse jogador.' end
        return { name = name, ids = ids }
    end

    local ident = normalizeIdentifier(input)
    if not ident:match('^[%w]+:.+$') then
        return nil, 'identificador inválido. Use license:..., steam:..., discord:..., fivem:... ou o SteamID64 puro.'
    end
    if ident:sub(1, 3) == 'ip:' then
        return nil, 'não cadastre ip: (todo mundo na mesma internet entraria). Use license: ou steam:.'
    end
    return { name = ident, ids = { ident } }
end

local function addPerm(input, by)
    if #perms.users >= MAX_USERS then
        return nil, ('a lista de liberados já está cheia (%d).'):format(MAX_USERS)
    end

    local target, why = resolveTarget(input)
    if not target then return nil, why end

    local existing = findEntryByIdentities(target.ids)
    if existing then return nil, ('%s já está liberado.'):format(existing.name) end

    local entry = {
        key = entryKey(target.ids),
        name = target.name,
        ids = target.ids,
        by = by,
        at = os.date('%Y-%m-%d %H:%M'),
    }
    perms.users[#perms.users + 1] = entry
    persistPerms()
    return entry
end

local function removePerm(key)
    local entry, i = findEntry(key)
    if not entry then return nil end
    table.remove(perms.users, i)
    persistPerms()
    return entry
end

-- ---------------------------------------------------------------- arquivo

local function revisionOf(entry)
    local n = type(entry) == 'table' and tonumber(entry.revision) or nil
    if n and n == n and n >= 0 and n < 9007199254740991 then return n end
end

local function relativeMetaPath(p)
    if type(p) ~= 'string' then return nil end
    p = p:gsub('\\', '/'):gsub('^%./', '')
    if p == '' or p:find('[:%z]') or p:sub(1, 1) == '/' or p:sub(1, 1) == '@' then return nil end
    for part in p:gmatch('[^/]+') do if part == '..' then return nil end end
    return p
end

-- Entrada quebrada não pode derrubar o boot nem invalidar o XML.
local function loadSaves()
    local raw = LoadResourceFile(RES, 'saves.json')
    if not raw or raw == '' then return end

    local ok, data = pcall(json.decode, raw)
    if not ok or type(data) ~= 'table' then
        print('[fullmec] saves.json não é um JSON válido; o arquivo foi mantido e o resource começou sem tunes.')
        return
    end

    local clean, ignored, badSource = {}, 0, 0
    for hash, entry in pairs(data) do
        local name = ''
        if type(entry) == 'table' and type(entry.name) == 'string' then
            name = entry.name:gsub('[^%w_%-]', ''):sub(1, 32):upper()
        end
        if type(entry) == 'table' and type(entry.source) == 'table'
            and type(entry.source.backup) == 'string' and entry.source.backup:match('^BACKUPS/[^/]+__data_handling%.meta$') then
            local backup = LoadResourceFile(RES, entry.source.backup)
            local bs = backup and findHandlingItem(backup, entry.handling or name)
            local be = bs and select(2, findHandlingItem(backup, entry.handling or name))
            if bs and be then
                local model = backup:sub(bs, be):match('<handlingname>([^<]+)</handlingname>')
                local vehicleName = tostring(entry.name or ''):gsub('[^%w_%-]', ''):upper()
                if model and vehicleName ~= '' then
                    local individual = vehicleHandlingBackupPath(hash)
                    if individual and not LoadResourceFile(RES, individual) then
                        local ok = SaveResourceFile(RES, individual, backup:sub(bs, be) .. '\n', -1)
                        if ok then entry.source.backup = individual end
                    else
                        entry.source.backup = individual or entry.source.backup
                    end
                end
            end
        end

        if type(hash) == 'string' and name ~= '' and type(entry.values) == 'table' then
            local source = entry.source
            if source ~= nil then
                local validSource = type(source) == 'table'
                    and type(source.resource) == 'string' and source.resource ~= ''
                    and source.resource:match('^[%w_.%-]+$')
                    and relativeMetaPath(source.path)
                if not validSource then
                    source = nil
                    badSource = badSource + 1
                end
            end

            clean[hash] = {
                name = name,
                handling = type(entry.handling) == 'string'
                    and string.upper(entry.handling:gsub('[^%w_%-]', '')):gsub('%s+', '') or nil,
                values = entry.values,
                flags = type(entry.flags) == 'table' and entry.flags or nil,
                by = type(entry.by) == 'string' and entry.by:sub(1, 40) or nil,
                at = type(entry.at) == 'string' and entry.at or nil,
                revision = revisionOf(entry),
                sub = (entry.sub == 'CCarHandlingData' or entry.sub == 'CBikeHandlingData') and entry.sub or nil,
                persisted = source and entry.persisted == true or nil,
                source = source and {
                    resource = type(source.resource) == 'string' and source.resource or nil,
                    path = relativeMetaPath(source.path),
                    backup = relativeMetaPath(source.backup),
                } or nil,
            }
        else
            ignored = ignored + 1
        end
    end

    saves = clean
    if ignored > 0 then
        print(('[fullmec] saves.json: %d entrada(s) inválida(s) ignorada(s).'):format(ignored))
    end
    if badSource > 0 then
        print(('[fullmec] saves.json: %d tune(s) com origem inválida (o tune continua, só não restaura o arquivo do carro).'):format(badSource))
    end
end

local function persist()
    if not SaveResourceFile(RES, 'saves.json', json.encode(saves, { indent = true }), -1) then
        print('[fullmec] não consegui gravar saves.json: o tune só está na memória até o próximo restart.')
    end
end

-- ---------------------------------------------------------------- handling.meta do FULLMEC

-- Além de aplicar no veículo em tempo real, o FULLMEC regrava data/handling.meta com todos os
-- tunes salvos. Esse arquivo está declarado como data_file HANDLING_FILE no fxmanifest, então o
-- jogo passa a tratar aqueles números como a handling ORIGINAL do modelo: vale para todo mundo,
-- desde o spawn, e é o único jeito de gravar flags e câmbio de forma permanente (o handling.meta
-- do jogo fica dentro de RPF e não pode ser editado).

local function f6(n)
    return string.format('%.6f', n)
end

-- Mesmo com o saves.json validado, o XML é a última barreira: nome e flags que não
-- casem com o formato esperado viram o padrão em vez de quebrar o arquivo do jogo.
local function xmlName(name)
    name = tostring(name or ''):gsub('[^%w_%-]', ''):sub(1, 32):upper()
    if name == '' then return 'VEHICLE' end
    return name
end

local function xmlFlag(value, default)
    if type(value) == 'string' then
        value = value:gsub('%s+', '')
        if value ~= '' and #value <= 32 and value:match('^[%w_]+$') then return value end
    end
    return default
end

-- Campos que moram dentro do <SubHandlingData>: CCarHandlingData (carro) e CBikeHandlingData
-- (moto — é onde fica o empino). Não existe native para nenhum dos dois blocos: o valor só
-- entra no veículo pelo arquivo, no Salvar.
local SUB_CLS = { CCarHandlingData = true, CBikeHandlingData = true }
local SUB_DEFAULTS = {
    CCarHandlingData  = Config.CCarDefaults,
    CBikeHandlingData = Config.BikeDefaults,
}
local SubFields = { CCarHandlingData = {}, CBikeHandlingData = {} }
for _, f in ipairs(Config.Fields) do
    local list = SubFields[f.cls]
    if list then list[#list + 1] = f end
end
local function isSubClass(cls) return SUB_CLS[cls] == true end

-- Classe do bloco de um tune: o client diz qual é (moto = CBikeHandlingData). Sem isso cai no
-- bloco de carro, que era o único suportado antes.
local function subClassOf(tune)
    local cls = tune and tune.sub
    if SUB_CLS[cls] then return cls end
    return 'CCarHandlingData'
end
-- A referência original daquele bloco: no caso da moto são os números de fábrica do modelo
-- exato. Sem isso o override escreveria zeros em inclinação/empino e a moto ficaria
-- inpilotável mesmo sem ninguém ter mexido na aba Moto.
local function subRef(cls, handlingName)
    if cls ~= 'CBikeHandlingData' then return nil end
    local refs = Config.BikeRefs
    if type(refs) ~= 'table' or type(handlingName) ~= 'string' then return nil end
    local r = refs[handlingName]
    return type(r) == 'table' and r or nil
end

-- Bloco que este tune escreve. O client manda a classe, mas um tune salvo por versão antiga
-- marcou moto como carro (a detecção de moto só existia por uma native). A referência do
-- modelo é a prova: ela só existe para moto, então ela conserta o tune velho sozinho.
local function tuneSubClass(e, handlingName)
    if subRef('CBikeHandlingData', handlingName) then return 'CBikeHandlingData' end
    return subClassOf(e)
end

-- Lista final de um bloco de SubHandlingData. Ordem de grandeza: o que o admin salvou >
-- a referência real do modelo (Config.BikeRefs) > o padrão do config > o def do campo.
local function subValues(cls, values, ref)
    local out, order, seen = {}, {}, {}
    for _, c in ipairs(SUB_DEFAULTS[cls] or {}) do
        if not seen[c.key] then
            seen[c.key] = true
            order[#order + 1] = c.key
        end
        local r = type(ref) == 'table' and tonumber(ref[c.key]) or nil
        out[c.key] = r or tonumber(c.value) or 0
    end
    for _, f in ipairs(SubFields[cls] or {}) do
        if not seen[f.key] then
            seen[f.key] = true
            order[#order + 1] = f.key
        end
        local v = tonumber(values and values[f.id])
        if v then out[f.key] = v elseif out[f.key] == nil then out[f.key] = tonumber(f.def) or 0 end
    end
    return out, order
end

-- declaração antecipada: a resolução do nome efetivo da handling precisa dos leitores de
-- vehicles.meta, que só são definidos mais abaixo neste arquivo.
local handlingNameFor
local forgetHandlingNames

-- Monta um bloco <Item type="CHandlingData"> a partir dos valores JÁ VALIDADOS pelo servidor.
-- Nada aqui vem de texto digitado pelo cliente, então não tem como quebrar o XML do jogo.
local function buildItem(name, values, flags, ind, sub, ref)
    values = type(values) == 'table' and values or {}
    flags = type(flags) == 'table' and flags or {}
    ind = ind or ''
    local cls = isSubClass(sub) and sub or 'CCarHandlingData'
    local d = Config.DefaultFlags
    local L = {}
    local function line(depth, text)
        L[#L + 1] = ind .. string.rep('  ', depth) .. text
    end

    line(0, '<Item type="CHandlingData">')
    line(1, ('<handlingName>%s</handlingName>'):format(xmlName(name)))

    local done = {}
    for _, f in ipairs(Config.Fields) do
        if not SUB_CLS[f.cls] then
            if f.kind == 'vec' then
                if not done[f.key] then
                    done[f.key] = true
                    local function ax(a)
                        return f6(tonumber(values[f.key .. '_' .. a]) or f.def or 0)
                    end
                    line(1, ('<%s x="%s" y="%s" z="%s" />'):format(f.key, ax('x'), ax('y'), ax('z')))
                end
            elseif f.kind == 'int' then
                line(1, ('<%s value="%d" />'):format(f.key, math.floor(tonumber(values[f.id]) or f.def or 0)))
            else
                line(1, ('<%s value="%s" />'):format(f.key, f6(tonumber(values[f.id]) or f.def or 0)))
            end
        end
    end

    line(1, ('<strModelFlags>%s</strModelFlags>'):format(xmlFlag(flags.modelFlags, d.modelFlags)))
    line(1, ('<strHandlingFlags>%s</strHandlingFlags>'):format(xmlFlag(flags.handlingFlags, d.handlingFlags)))
    line(1, ('<strDamageFlags>%s</strDamageFlags>'):format(xmlFlag(flags.damageFlags, d.damageFlags)))
    line(1, ('<AIHandling>%s</AIHandling>'):format(xmlFlag(flags.ai, d.ai)))
    line(1, '<SubHandlingData>')
    line(2, ('<Item type="%s">'):format(cls))
    local subv, order = subValues(cls, values, ref)
    for _, key in ipairs(order) do
        line(3, ('<%s value="%s" />'):format(key, f6(subv[key] or 0)))
    end
    -- strAdvancedFlags só existe dentro do bloco de carro
    if cls == 'CCarHandlingData' then
        line(3, ('<strAdvancedFlags>%s</strAdvancedFlags>'):format(xmlFlag(flags.advancedFlags, d.advancedFlags)))
    end
    line(2, '</Item>')
    line(2, '<Item type="NULL" />')
    line(2, '<Item type="NULL" />')
    line(1, '</SubHandlingData>')
    line(0, '</Item>')

    return table.concat(L, '\n')
end

-- Um tune PERSISTIDO tem a linha escrita no handling.meta que veio junto com o carro. Nesse
-- caso o override do FULLMEC seria uma SEGUNDA entrada com o mesmo <handlingName>, e o jogo
-- monta uma só, em ordem de resource: quem ganha fica sendo sorte de calendário. Então o
-- arquivo do carro é a fonte e o override fica de fora.
local function isPersisted(e)
    return type(e) == 'table' and e.persisted == true
        and type(e.source) == 'table'
        and type(e.source.resource) == 'string' and e.source.resource ~= ''
        and type(e.source.path) == 'string' and e.source.path ~= ''
end

-- A mesma eleição governa disco, persistência e payload, independentemente de pairs().
local function canonicalTunes()
    local byName, list = {}, {}
    local function newer(a, b)
        local ar, br = revisionOf(a.e), revisionOf(b.e)
        if ar ~= br then return (ar or -1) > (br or -1) end
        local at, bt = tostring(a.e.at or ''), tostring(b.e.at or '')
        if at ~= bt then return at > bt end
        local ai, bi = a.e.by == 'data/handling.meta', b.e.by == 'data/handling.meta'
        if ai ~= bi then return not ai end
        return tostring(a.hash) > tostring(b.hash)
    end
    for hash, e in pairs(saves) do
        local name = handlingNameFor(hash, e).name
        local it = { hash = hash, e = e, name = name }
        if not byName[name] or newer(it, byName[name]) then byName[name] = it end
    end
    for _, it in pairs(byName) do list[#list + 1] = it end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list, byName
end

local function propagateTune(name, winner)
    for hash, e in pairs(saves) do
        if handlingNameFor(hash, e).name == name then
            for _, key in ipairs({ 'values', 'flags', 'revision', 'sub', 'at', 'by', 'source', 'persisted' }) do
                e[key] = winner[key]
            end
            e.handling = name
        end
    end
end

local function buildMeta()
    local out = { '<?xml version="1.0" encoding="UTF-8"?>', '<CHandlingDataMgr>', '  <HandlingData>' }
    local skipped = {}
    for _, it in ipairs(canonicalTunes()) do
        if isPersisted(it.e) then
            skipped[#skipped + 1] = ('%s (%s/%s)'):format(it.name, it.e.source.resource, it.e.source.path)
        else
            local cls = tuneSubClass(it.e, it.name)
            out[#out + 1] = buildItem(it.name, it.e.values, it.e.flags, '    ', cls, subRef(cls, it.name))
        end
    end
    out[#out + 1] = '  </HandlingData>'
    out[#out + 1] = '</CHandlingDataMgr>'
    return table.concat(out, '\n') .. '\n', skipped
end

-- Cópia do data/handling.meta do próprio FULLMEC dentro de BACKUPS. Com a persistência na
-- origem, entradas SAEM do override, então o arquivo que o jogo monta muda de tamanho: sem
-- cópia nenhuma, não haveria caminho de volta.
-- dated = false: guarda só a primeira versão (nunca sobrescreve). dated = true: snapshot com
-- data, para o "persistir" manual.
local OVERRIDE_BAK = BACKUP_DIR .. '/OVERRIDE__data_handling.meta'

local function snapshotOverride(dated)
    local cur = LoadResourceFile(RES, 'data/handling.meta')
    if not cur or cur == '' then return nil end

    local alvo = dated
        and (('%s/OVERRIDE_%s__data_handling.meta'):format(BACKUP_DIR, os.date('%Y%m%d-%H%M')))
        or OVERRIDE_BAK
    if not dated and LoadResourceFile(RES, OVERRIDE_BAK) then return nil end

    local ok, res = pcall(SaveResourceFile, RES, alvo, cur, -1)
    if not ok or res == false then
        print(('[fullmec] não consegui snapshotar data/handling.meta em %s/%s')
            :format(BACKUP_DIR, alvo))
        return nil
    end
    return alvo
end

local function persistMeta()
    if Config.WriteHandlingMeta == false then return nil, true end

    local meta, skipped = buildMeta()
    local anterior = LoadResourceFile(RES, 'data/handling.meta')
    if anterior and anterior ~= meta then snapshotOverride(false) end

    if not SaveResourceFile(RES, 'data/handling.meta', meta, -1) then
        print('[fullmec] não consegui gravar data/handling.meta (a pasta data existe?).')
        return skipped, false
    end
    for _, s in ipairs(skipped or {}) do
        print(('[fullmec] %s: a linha está no arquivo do carro, então não é repetida no override')
            :format(s))
    end
    return skipped, true
end

-- ---------------------------------------------------------------- handling original do carro

-- O FULLMEC acha o handling.meta que veio junto com o carro dentro dos resources, guarda uma
-- cópia em BACKUP_HANDLING e substitui SÓ a entrada daquele modelo pelos valores salvos,
-- mantendo o resto do arquivo (e os campos que o menu não mexe) exatamente como estavam.

local pathCache = {}
local sourceIndex = nil
local sourceDups = {}
local indexAt = 0
local indexing = false
local stoppedResources = {}

local function resourceStarted(res)
    if stoppedResources[res] then return false end
    local ok, st = pcall(GetResourceState, res)
    if ok and type(st) == 'string' then return st == 'started' end
    local ok2, v = pcall(IsResourceStarted, res)
    if ok2 and v ~= nil then return v == true or v == 1 end
    return true -- harness sem natives de estado
end

-- Fallback estático: tokeniza literais e descarta comentários, nunca executa o manifest.
local function manifestDataPaths(raw, kind)
    local tokens, pos = {}, 1
    while pos <= #raw do
        local rest = raw:sub(pos)
        local comment = rest:sub(1, 2) == '--'
        local start = comment and 3 or 1
        local eq = rest:sub(start):match('^%[(=*)%[')
        if eq then
            local close = ']' .. eq .. ']'
            local last = rest:find(close, start + #eq + 2, true)
            if not last then break end
            if not comment then tokens[#tokens + 1] = { text = rest:sub(start + #eq + 2, last - 1), literal = true } end
            pos = pos + last + #close - 1
        elseif comment then
            pos = raw:find('\n', pos, true) or (#raw + 1)
        elseif rest:match('^%s') then
            pos = pos + 1
        elseif rest:sub(1, 1) == '"' or rest:sub(1, 1) == "'" then
            local q, j, chars = rest:sub(1, 1), 2, {}
            while j <= #rest and rest:sub(j, j) ~= q do
                if rest:sub(j, j) == '\\' then j = j + 1 end
                chars[#chars + 1] = rest:sub(j, j)
                j = j + 1
            end
            if j > #rest then break end
            tokens[#tokens + 1] = { text = table.concat(chars), literal = true }
            pos = pos + j
        else
            local word = rest:match('^[%a_][%w_]*') or rest:sub(1, 1)
            tokens[#tokens + 1] = { text = word }
            pos = pos + #word
        end
    end
    local out = {}
    for i, token in ipairs(tokens) do
        if not token.literal and token.text == 'data_file' then
            local j = i + 1
            if tokens[j] and tokens[j].text == '(' then j = j + 1 end
            if tokens[j] and tokens[j].literal and tokens[j].text == kind then
                j = j + 1
                if tokens[j] and tokens[j].text == ',' then j = j + 1 end
                local paths, valid = {}, true
                if tokens[j] and not tokens[j].literal and tokens[j].text == '{' then
                    j = j + 1
                    while tokens[j] and tokens[j].literal do
                        paths[#paths + 1] = tokens[j].text
                        j = j + 1
                        if tokens[j] and tokens[j].text == ',' then j = j + 1 else break end
                    end
                    valid = tokens[j] and tokens[j].text == '}' and not tokens[j].literal
                    j = j + 1
                elseif tokens[j] and tokens[j].literal then
                    paths[1] = tokens[j].text
                    j = j + 1
                else
                    valid = false
                end
                if tokens[j] and (tokens[j].text == '.' or tokens[j].text == '+' or tokens[j].text == '(') then valid = false end
                if valid then for _, p in ipairs(paths) do out[#out + 1] = p end end
            end
        end
    end
    return out
end

local function declaredPaths(res, kind)
    if not resourceStarted(res) then return {} end
    local key = res .. '/' .. kind
    if pathCache[key] then return pathCache[key] end
    local declared, known, paths, seen = {}, {}, {}, {}
    if type(GetNumResourceMetadata) == 'function' and type(GetResourceMetadata) == 'function' then
        local function metadata(name)
            local out = {}
            local ok, n = pcall(GetNumResourceMetadata, res, name)
            if ok then
                for i = 0, (tonumber(n) or 0) - 1 do
                    local good, value = pcall(GetResourceMetadata, res, name, i)
                    out[i + 1] = good and value or false
                end
            end
            return out
        end
        local extra = metadata('data_file_extra')
        for i, value in ipairs(metadata('data_file')) do
            if value == kind and type(extra[i]) == 'string' then
                local ok, decoded = pcall(json.decode, extra[i])
                if ok then
                    if type(decoded) == 'string' then declared[#declared + 1] = decoded end
                    if type(decoded) == 'table' then
                        for _, p in ipairs(decoded) do if type(p) == 'string' then declared[#declared + 1] = p end end
                    end
                end
            end
        end
        known = metadata('file')
    else
        for _, manifest in ipairs({ 'fxmanifest.lua', '__resource.lua' }) do
            local raw = LoadResourceFile(res, manifest)
            if raw then declared = manifestDataPaths(raw, kind) break end
        end
    end
    local function add(p)
        p = relativeMetaPath(p)
        if p and not p:find('[*?]') and not seen[p] and LoadResourceFile(res, p) ~= nil then
            seen[p] = true
            paths[#paths + 1] = p
        end
    end
    for _, p in ipairs(declared) do
        p = relativeMetaPath(p)
        if p then
            if p:find('[*?]') then
                local pattern, i = '^', 1
                while i <= #p do
                    local c = p:sub(i, i)
                    if p:sub(i, i + 2) == '**/' then
                        pattern = pattern .. '.*' i = i + 3
                    elseif p:sub(i, i + 1) == '**' then
                        pattern = pattern .. '.*' i = i + 2
                    else
                        pattern = pattern .. (c == '*' and '[^/]*' or c == '?' and '[^/]' or c:gsub('([%^%$%(%)%%%.%[%]%+%-])', '%%%1'))
                        i = i + 1
                    end
                end
                local matched = false
                for _, file in ipairs(known) do
                    file = relativeMetaPath(file)
                    if file and not file:find('[*?]') and file:match(pattern .. '$') and LoadResourceFile(res, file) ~= nil then
                        add(file) matched = true
                    end
                end
                print(('[fullmec] %s %s: glob %s %s; expansão limitada aos caminhos reais da metadata file, sem adivinhar arquivos.')
                    :format(res, kind, p, matched and 'resolvido parcialmente pela metadata' or 'não resolvido'))
            else
                add(p)
            end
        end
    end
    table.sort(paths)
    pathCache[key] = paths
    return paths
end

local function metaPaths(res)
    return declaredPaths(res, 'HANDLING_FILE')
end

local function declaredHandlingSource(hit)
    if type(hit) ~= 'table' or not resourceStarted(hit.resource) then return false end
    for _, p in ipairs(metaPaths(hit.resource)) do if p == hit.path then return true end end
    return false
end

local function countKeys(t)
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    return n
end

local function buildIndex()
    if indexing then return end
    indexing = true

    -- Um resource pode ter sido atualizado/restartado e mudado o caminho do handling:
    -- a próxima varredura relê os manifests em vez de usar o cache antigo.
    pathCache = {}

    local idx = {}
    local dup = {}
    local files = 0
    local parados = 0
    local total = GetNumResources() or 0

    for i = 0, total - 1 do
        local res = GetResourceByFindIndex(i)
        if res and res ~= RES then
            if not resourceStarted(res) then
                parados = parados + 1
            else
                for _, path in ipairs(metaPaths(res)) do
                    local raw = LoadResourceFile(res, path)
                    if raw and raw:find('CHandlingData', 1, true) then
                        files = files + 1
                        local low, seen = raw:lower():gsub('<!%-%-.-%-%->', ''), {}
                        for model in low:gmatch('<handlingname%s*>([^<]-)</handlingname>') do
                            model = model:upper():gsub('%s+', '')
                            if model ~= '' and not seen[model] then
                                seen[model] = true
                                local aqui = { resource = res, path = path }
                                local antes = idx[model]
                                if not antes then
                                    idx[model] = aqui
                                elseif antes.resource ~= res or antes.path ~= path then
                                    -- mesmo <handlingName> montado por dois resources: o jogo fica
                                    -- com um e o outro é duplicata. Nada é decidido pelo FULLMEC
                                    -- aqui, só registrado para o fullmec_duplicatas mostrar.
                                    dup[model] = dup[model] or { antes }
                                    dup[model][#dup[model] + 1] = aqui
                                end
                            end
                        end
                    end
                end
            end
        end
        if i % 20 == 19 then Wait(0) end
    end

    sourceIndex = idx
    sourceDups = dup
    indexAt = GetGameTimer()
    indexing = false
    print(('[fullmec] handling original localizado: %d modelo(s) em %d arquivo(s) de resource%s')
        :format(countKeys(idx), files,
            parados > 0 and (' (%d resource(s) parado(s) no disco foram ignorados)'):format(parados) or ''))
    if countKeys(dup) > 0 then
        print(('[fullmec] %d modelo(s) com a mesma handling em mais de um resource iniciado: veja fullmec_duplicatas')
            :format(countKeys(dup)))
    end
end

local function findSource(model)
    if not sourceIndex then buildIndex() end

    local hit = sourceIndex and sourceIndex[model]
    if hit then return hit end

    -- Carro novo no servidor (resource adicionado com o FULLMEC já rodando): refaz a busca
    -- na hora. O respiro de 30 s evita varrer tudo de novo a cada Salvar de carro do GTA,
    -- que nunca vai estar em resource nenhum.
    if GetGameTimer() - indexAt > 30000 then
        buildIndex()
        hit = sourceIndex and sourceIndex[model]
    end
    return hit
end

-- Devolve o começo e o fim (posições do "<Item" e do "</Item>") do item que abre em openS.
-- Conta os <Item> aninhados e ignora os que fecham sozinhos (<Item type="NULL" />).
local function findItemRange(low, openS)
    local depth = 0
    local pos = openS

    while true do
        local o = low:find('<item[%s/>]', pos)
        local c = low:find('</item%s*>', pos)
        if not c then return nil end

        if o and o < c then
            local gt = low:find('>', o, true)
            if not gt then return nil end
            if low:sub(gt - 1, gt) ~= '/>' then depth = depth + 1 end
            pos = gt + 1
        else
            local gt = low:find('>', c, true) or c
            depth = depth - 1
            if depth <= 0 then return c, gt end
            pos = gt + 1
        end
    end
end

-- Acha o <Item type="CHandlingData"> cujo <handlingName> é o modelo (sem diferenciar maiúsculas).
findHandlingItem = function(xml, model)
    local low = xml:lower():gsub('<!%-%-.-%-%->', function(c) return string.rep(' ', #c) end)
    local want = model:upper():gsub('%s+', '')
    local init = 1

    while true do
        local s = low:find('<item%s+type%s*=%s*[\'"]chandlingdata[\'"]', init)
        if not s then return nil end

        local cs, ce = findItemRange(low, s)
        if not cs then return nil end

        local name = low:sub(s, ce):match('<handlingname%s*>([^<]-)</handlingname>')
        if name and name:upper():gsub('%s+', '') == want then
            return s, ce
        end

        init = ce + 1
    end
end

local function valueText(f, v)
    v = tonumber(v) or tonumber(f.def) or 0
    if f.kind == 'int' then return string.format('%d', math.floor(v + 0.5)) end
    return f6(v)
end

-- Troca o valor de uma tag <campo value="..."/> sem tocar no resto da linha.
local function setAttrValue(block, key, value)
    local low = block:lower()
    local s, e = low:find('<' .. key:lower() .. '%s+value%s*=%s*[\'"]')
    if not s then return block, false end

    local q = block:sub(e, e)
    local vend = block:find(q, e + 1, true)
    if not vend then return block, false end

    return block:sub(1, e) .. value .. block:sub(vend), true
end

-- Troca os atributos x/y/z de um <campo x="..." y="..." z="..." />.
local function setVecValue(block, key, axes)
    local low = block:lower()
    local s = low:find('<' .. key:lower() .. '[%s/>]')
    if not s then return block, false end

    local gt = low:find('>', s, true)
    if not gt then return block, false end

    local tag = block:sub(s, gt)
    local changed = false

    for axis, value in pairs(axes) do
        local ltag = tag:lower()
        local as, ae = ltag:find('[%s/]' .. axis:lower() .. '%s*=%s*[\'"]')
        if as then
            local q = tag:sub(ae, ae)
            local vend = tag:find(q, ae + 1, true)
            if vend then
                tag = tag:sub(1, ae) .. value .. tag:sub(vend)
                changed = true
            end
        end
    end

    if not changed then return block, false end
    return block:sub(1, s - 1) .. tag .. block:sub(gt + 1), true
end

-- Troca o texto de uma tag de flags (<strModelFlags>440010</strModelFlags>).
local function setTagText(block, tag, value)
    local low = block:lower()
    local lt = tag:lower()
    local s, e = low:find('<' .. lt .. '%s*>')
    if not s then return block, false end

    local cs = low:find('</' .. lt .. '%s*>', e + 1)
    if not cs then return block, false end

    return block:sub(1, e) .. value .. block:sub(cs), true
end

local function readFlagsFromBlock(block)
    local low = block:lower()
    local out = {}

    for _, ft in ipairs({
        { key = 'modelFlags', tag = 'strmodelflags' },
        { key = 'handlingFlags', tag = 'strhandlingflags' },
        { key = 'damageFlags', tag = 'strdamageflags' },
        { key = 'ai', tag = 'aihandling' },
        { key = 'advancedFlags', tag = 'stradvancedflags' },
    }) do
        local s, e = low:find('<' .. ft.tag .. '%s*>')
        if s then
            local cs = low:find('</' .. ft.tag .. '%s*>', e + 1)
            if cs then
                local v = block:sub(e + 1, cs - 1):gsub('%s+', '')
                if v ~= '' and #v <= 32 and v:match('^[%w_]+$') then out[ft.key] = v end
            end
        end
    end

    return out
end

-- Se o admin não mexeu nas flags (o menu manda o padrão), mantém as flags que o carro já tinha.
-- Assim salvar o handling não troca o strHandlingFlags/advancedFlags original do modelo.
local function mergeFlags(incoming, original)
    local out = {}
    for key, default in pairs(Config.DefaultFlags) do
        local inb = incoming and incoming[key]
        local orig = original and original[key]
        if inb and orig and inb == default then
            out[key] = orig
        else
            out[key] = inb or orig or default
        end
    end
    return out
end

-- Início da linha onde começa a tag em pos (posição da quebra) e a indentação dela.
local function lineStartAt(text, pos)
    local pre = text:sub(1, pos - 1)
    local nl = pre:find('\r?\n[ \t]*$')
    return nl, (pre:match('([ \t]*)$') or '')
end

-- Monta um <Item type="CCarHandlingData"> / <Item type="CBikeHandlingData"> completo e já
-- indentado. strAdvancedFlags só existe no bloco de carro.
local function subItemXml(cls, values, advancedFlags, ind, crlf, ref)
    ind = ind or ''
    local subv, order = subValues(cls, values, ref)
    local L = { ind .. ('<Item type="%s">'):format(cls) }
    for _, key in ipairs(order) do
        L[#L + 1] = ind .. '  ' .. ('<%s value="%s" />'):format(key, f6(subv[key] or 0))
    end
    if cls == 'CCarHandlingData' then
        L[#L + 1] = ind .. '  ' .. ('<strAdvancedFlags>%s</strAdvancedFlags>'):format(advancedFlags)
    end
    L[#L + 1] = ind .. '</Item>'
    return table.concat(L, crlf)
end

-- Cria o item do bloco (carro ou moto) quando o veículo não tem um (dentro do SubHandlingData
-- que já existe, ou criando o SubHandlingData inteiro antes do </Item> da entrada).
local function insertSubItem(block, cls, values, advancedFlags, crlf, ref)
    local low = block:lower()
    local entryInd = low:match('[\r\n]([ \t]*)<handlingname')

    local sub = low:find('<subhandlingdata')
    if sub then
        local closeS = low:find('</subhandlingdata%s*>', sub)
        if closeS then
            local at, closeInd = lineStartAt(block, closeS)
            -- o item novo entra como irmão dos <Item type="NULL">: um nível abaixo do fechamento
            local itemInd = closeInd .. '  '
            local xml = subItemXml(cls, values, advancedFlags, itemInd, crlf, ref)
            if at then
                return block:sub(1, at - 1) .. crlf .. xml .. block:sub(at)
            end
            return block:sub(1, closeS - 1) .. xml .. block:sub(closeS)
        end
        -- SubHandlingData aberto e não fechado: não dá para inserir sem quebrar o XML
        return block
    end

    local closeItem = low:find('</item%s*>%s*$')
    if not closeItem then return block end

    local at, inner = lineStartAt(block, closeItem)
    -- o bloco novo fica no nível dos outros campos da entrada (ou um nível dentro do fechamento)
    local subInd = entryInd or (inner .. '  ')
    local xml = table.concat({
        subInd .. '<SubHandlingData>',
        subItemXml(cls, values, advancedFlags, subInd .. '  ', crlf, ref),
        subInd .. '</SubHandlingData>',
    }, crlf)
    if at then
        return block:sub(1, at - 1) .. crlf .. xml .. block:sub(at)
    end
    return block:sub(1, closeItem - 1) .. xml .. block:sub(closeItem)
end

-- Aplica os campos do bloco (CCarHandlingData de carro / CBikeHandlingData de moto) DENTRO do
-- <Item type="..."> correspondente. Se o veículo não tiver esse item, ele é criado (só quando
-- algum valor foge do padrão), porque fora do arquivo não existe native para esses campos.
local function patchSub(block, values, flags, crlf, cls, ref)
    cls = isSubClass(cls) and cls or 'CCarHandlingData'
    local isCar = cls == 'CCarHandlingData'
    local adv = isCar and (flags and flags.advancedFlags) or nil
    local advDefault = Config.DefaultFlags.advancedFlags
    local fields = SubFields[cls] or {}

    local s = block:lower():find('<item%s+type%s*=%s*[\'"]' .. cls:lower() .. '[\'"]')

    if not s then
        local need = adv ~= nil and adv ~= advDefault
        if not need then
            for _, f in ipairs(fields) do
                local v = tonumber(values and values[f.id])
                if v and (f.def == nil or v ~= f.def) then need = true break end
            end
        end
        if not need then return block end
        return insertSubItem(block, cls, values, adv or advDefault, crlf, ref)
    end

    local cs, ce = findItemRange(block:lower(), s)
    if not cs then return block end

    local sub = block:sub(s, ce)
    local missing = {}

    for _, f in ipairs(fields) do
        local v = tonumber(values and values[f.id])
        if v then
            local txt = valueText(f, v)
            local newC, ok = setAttrValue(sub, f.key, txt)
            if ok then
                sub = newC
            elseif v ~= 0 and (f.def == nil or v ~= f.def) then
                missing[#missing + 1] = ('<%s value="%s" />'):format(f.key, txt)
            end
        end
    end

    if adv then
        local newC, ok = setTagText(sub, 'strAdvancedFlags', adv)
        if ok then
            sub = newC
        elseif adv ~= advDefault then
            missing[#missing + 1] = ('<strAdvancedFlags>%s</strAdvancedFlags>'):format(adv)
        end
    end

    if #missing > 0 then
        local closeS = sub:lower():find('</item%s*>')
        if closeS then
            local at, closeInd = lineStartAt(sub, closeS)
            local tagInd = closeInd .. '  '
            if at then
                local lines = {}
                for _, m in ipairs(missing) do lines[#lines + 1] = tagInd .. m end
                sub = sub:sub(1, at - 1) .. crlf .. table.concat(lines, crlf) .. sub:sub(at)
            else
                sub = sub:sub(1, closeS - 1) .. table.concat(missing, ' ') .. sub:sub(closeS)
            end
        end
    end

    return block:sub(1, s - 1) .. sub .. block:sub(ce + 1)
end

-- Qual bloco escrever nesta entrada: o client diz (moto = CBikeHandlingData), mas um tune
-- salvo antes disso não sabe — aí o próprio arquivo responde, porque só moto tem
-- <Item type="CBikeHandlingData"> no SubHandlingData.
local function subClassFor(block, sub)
    if isSubClass(sub) then return sub end
    local low = block:lower()
    if low:find('<item%s+type%s*=%s*[\'"]cbikehandlingdata[\'"]') then return 'CBikeHandlingData' end
    return 'CCarHandlingData'
end

-- Reescreve a entrada do modelo: troca os valores que o menu edita e preserva todo o resto
-- (ordem, indentação, comentários e os campos que o FULLMEC não conhece).
local function patchItem(block, values, flags, sub, ref)
    local crlf = block:find('\r\n', 1, true) and '\r\n' or '\n'
    local low = block:lower()
    local indent = low:match('[\r\n]([ \t]*)<handlingname') or '  '

    local missing = {}
    local doneVec = {}

    for _, f in ipairs(Config.Fields) do
        if f.kind == 'vec' then
            if not doneVec[f.key] then
                doneVec[f.key] = true

                local axes, any, nonzero = {}, false, false
                for _, a in ipairs({ 'x', 'y', 'z' }) do
                    local v = tonumber(values[f.key .. '_' .. a])
                    if v then
                        axes[a] = f6(v)
                        any = true
                        if v ~= 0 then nonzero = true end
                    end
                end

                if any then
                    local newBlock, ok = setVecValue(block, f.key, axes)
                    if ok then
                        block = newBlock
                    elseif nonzero then
                        -- o carro não tem esse vetor no arquivo: só cria se o valor não for zero
                        missing[#missing + 1] = ('<%s x="%s" y="%s" z="%s" />'):format(
                            f.key,
                            axes.x or f6(0), axes.y or f6(0), axes.z or f6(0))
                    end
                end
            end
        elseif not SUB_CLS[f.cls] then
            local v = tonumber(values[f.id])
            if v then
                local txt = valueText(f, v)
                local newBlock, ok = setAttrValue(block, f.key, txt)
                if ok then
                    block = newBlock
                elseif v ~= 0 and (f.def == nil or v ~= f.def) then
                    -- o carro não tem esse campo: só cria se o admin colocou um valor de verdade
                    missing[#missing + 1] = ('<%s value="%s" />'):format(f.key, txt)
                end
            end
        end
    end

    local flagTags = {
        { key = 'modelFlags', tag = 'strModelFlags' },
        { key = 'handlingFlags', tag = 'strHandlingFlags' },
        { key = 'damageFlags', tag = 'strDamageFlags' },
        { key = 'ai', tag = 'AIHandling' },
    }

    for _, ft in ipairs(flagTags) do
        local v = flags and flags[ft.key]
        if v then
            local newBlock, ok = setTagText(block, ft.tag, v)
            if ok then
                block = newBlock
            elseif v ~= Config.DefaultFlags[ft.key] then
                missing[#missing + 1] = ('<%s>%s</%s>'):format(ft.tag, v, ft.tag)
            end
        end
    end

    -- campos do SubHandlingData (bloco de carro ou de moto): aplicados/inseridos no item da classe
    block = patchSub(block, values, flags, crlf, subClassFor(block, sub), ref)

    if #missing > 0 then
        local cur = block:lower()
        local at = cur:find('<subhandlingdata')
        if not at then
            at = cur:find('</item%s*>%s*$') or (#block + 1)
        end
        block = block:sub(1, at - 1) .. table.concat(missing, crlf .. indent) .. crlf .. indent .. block:sub(at)
    end

    return block
end

-- O FiveM não cria diretório ao gravar. Por isso o backup é UM arquivo plano dentro de
-- BACKUP_HANDLING (resource + caminho, com "_" no lugar das barras). No formato antigo
-- (BACKUP_HANDLING/<resource>/data/handling.meta) a gravação falhava na pasta inexistente.
local function safeBackupPath(resource, path)
    local res = tostring(resource):gsub('[^%w%._%-]', '_')
    local file = tostring(path):gsub('\\', '/'):gsub('[^%w%._%-]', '_')
    return BACKUP_DIR .. '/' .. res .. '__' .. file
end

-- BACKUP_HANDLING era o nome antigo da pasta; BACKUPS é o de hoje. O FiveM não lista
-- diretório nem move arquivo, então a migração é guiada pelo que o saves.json conhece: cada
-- tune guarda o caminho do próprio backup. Copia (nunca sobrescreve) e diz o que sobrou.
local function migrateBackups()
    if BACKUP_DIR == OLD_BACKUP_DIR then return 0 end

    local prefixo = OLD_BACKUP_DIR .. '/'
    local movidos, nomes = 0, {}
    for _, e in pairs(saves) do
        local velhos = {}
        if type(e.source) == 'table' then
            if type(e.source.backup) == 'string' then velhos[#velhos + 1] = e.source.backup end
            velhos[#velhos + 1] = safeBackupPath(e.source.resource or '', e.source.path or '')
        end

        for _, velho in ipairs(velhos) do
            local base = velho:match('^' .. prefixo .. '(.+)$')
            if base and not nomes[base] then
                nomes[base] = true
                local novo = BACKUP_DIR .. '/' .. base
                if not LoadResourceFile(RES, novo) then
                    local raw = LoadResourceFile(RES, velho)
                    if raw then
                        local ok, res = pcall(SaveResourceFile, RES, novo, raw, -1)
                        if ok and res ~= false then
                            movidos = movidos + 1
                            e.source.backup = novo
                        end
                    end
                end
            end
        end
    end

    if movidos > 0 then
        persist()
        print(('[fullmec] %d backup(s) migrado(s) de %s para %s; a pasta velha pode ser apagada à mão')
            :format(movidos, OLD_BACKUP_DIR, BACKUP_DIR))
    end
    return movidos
end

-- Alerta de escrita: nem todo campo de handling.meta é devolvido pelas natives de handling
-- (o jogo responde 0). Se o 0 fosse para o arquivo sem avisar, o carro perdia o valor que
-- o autor do addon escreveu. Aqui só AVISA: nada é trocado por baixo do menu.
local function zeroedFields(block, values)
    local low = block:lower()
    local out = {}

    for _, f in ipairs(Config.Fields) do
        if not SUB_CLS[f.cls] and tonumber(values[f.id]) == 0 then
            local cur = tonumber(low:match('<' .. f.key:lower() .. '%s+value%s*=%s*"([%-%+%.%d]+)"'))
            if cur and cur ~= 0 then
                out[#out + 1] = ('%s: o arquivo tem %s e o menu mandou 0'):format(f.id, tostring(cur))
            end
        end
    end

    return out
end

local function validHandlingXml(raw)
    local low = raw:lower():gsub('<!%-%-.-%-%->', '')
    if not low:find('<chandlingdatamgr%s*>') or not low:find('</chandlingdatamgr%s*>%s*$')
        or not low:find('<handlingdata%s*>') or not low:find('</handlingdata%s*>') then
        return false, 'raiz/HandlingData inválida'
    end
    local depth = 0
    for slash, tag, attrs in low:gmatch('<(/?)([%w_]+)([^>]*)>') do
        if tag == 'item' then
            if slash == '/' then depth = depth - 1
            elseif not attrs:match('/%s*$') then depth = depth + 1 end
            if depth < 0 then return false, '<Item> fora de ordem' end
        end
    end
    return depth == 0, '<Item> desequilibrado'
end

local function saveHandlingAtSource(model, values, flags, sub, preferred, vehicleHash, previousSource)
    local hit
    if declaredHandlingSource(preferred) then
        local raw = LoadResourceFile(preferred.resource, preferred.path)
        if raw and findHandlingItem(raw, model) then hit = preferred end
    end
    hit = hit or findSource(model)
    if not hit or not declaredHandlingSource(hit) then return nil, 'não achei esse modelo em HANDLING_FILE declarado de resource iniciado', 'notfound' end

    local raw = LoadResourceFile(hit.resource, hit.path)
    if not raw then
        return nil, ('não consegui ler %s/%s'):format(hit.resource, hit.path), 'read'
    end

    local s, e = findHandlingItem(raw, model)
    if not s then
        return nil, ('%s/%s não tem a entrada %s'):format(hit.resource, hit.path, model), 'notfound'
    end

    local block = raw:sub(s, e)
    local effFlags = mergeFlags(flags, readFlagsFromBlock(block))
    local newBlock = patchItem(block, values, effFlags, sub, subRef(subClassFor(block, sub), model))
    local zeroed = zeroedFields(block, values)

    -- BACKUPS contém somente a entrada original deste modelo; o handling.meta ativo
    -- continua no resource do addon e não é copiado para a pasta do FULLMEC.
    local backupPath, backupWhy = ensureVehicleHandlingBackup(
        vehicleHash or (modelHashKey and modelHashKey(model) or 0), model, model, hit.resource, hit.path, block,
        previousSource and previousSource.backup)
    if not backupPath then return nil, backupWhy, 'backup', hit.resource, effFlags end

    local newRaw = raw:sub(1, s - 1) .. newBlock .. raw:sub(e + 1)
    if newRaw ~= raw then
        local ok, wres = pcall(SaveResourceFile, hit.resource, hit.path, newRaw, -1)
        if not ok or wres == false then
            -- No FiveM atual (artifact 28954+) escrita de um resource dentro de outro é
            -- bloqueada por padrão. A saída é liberar no server.cfg, antes dos ensure:
            --   add_filesystem_permission FULLMEC write <resource do carro>
            print(('[fullmec] NÃO consegui escrever em %s/%s.'):format(hit.resource, hit.path))
            print(('[fullmec] se este servidor usa o sandbox novo do FiveM, libere no server.cfg: add_filesystem_permission %s write %s'):format(RES, hit.resource))
            return nil, ('escrita em %s/%s bloqueada pelo FiveM'):format(hit.resource, hit.path), 'blocked', hit.resource, effFlags
        end
    end

    if #zeroed > 0 then
        print(('[fullmec] %s: campo(s) que o jogo não devolve na leitura serão gravados como 0 em %s/%s -> %s')
            :format(model, hit.resource, hit.path, table.concat(zeroed, ' | ')))
    end

    return {
        resource = hit.resource,
        path = hit.path,
        backup = backupPath,
        flags = effFlags,
        changed = newRaw ~= raw,
        zeroed = zeroed,
        sub = subClassFor(block, sub),
    }
end

-- Volta a entrada do modelo para o arquivo original guardado no BACKUP_HANDLING.
local function restoreSource(entry)
    local s = entry.source
    if not s or not s.resource or not s.path then return false end

    -- a linha no arquivo do carro está sob o nome que o JOGO lê (handlingId), não sob o
    -- nome de exibição que aparece no painel
    local hname = entry.handling or entry.name
    if type(hname) ~= 'string' or hname == '' then return false end

    -- s.backup é o caminho usado no Salvar; safeBackupPath é o formato plano atual.
    -- Tenta os três: o caminho anotado no Salvar, o formato plano atual e a pasta velha,
    -- porque tune salvo antes desta mudança aponta para BACKUP_HANDLING.
    local flatPath = safeBackupPath(s.resource, s.path)
    local velhoPath = OLD_BACKUP_DIR .. '/' .. (flatPath:match('^[^/]+/(.+)$') or flatPath)
    local bak
    for _, candidate in ipairs({ s.backup or '', flatPath, velhoPath }) do
        if candidate ~= '' then
            bak = LoadResourceFile(RES, candidate)
            if bak then break end
        end
    end

    local cur = LoadResourceFile(s.resource, s.path)
    if not bak or not cur then return false end

    local bs, be = findHandlingItem(bak, hname)
    if not bs then
        -- Backup novo: contém só o <Item> original deste veículo.
        local open = bak:find('<Item', 1, true)
        if not open then return false end
        bs, be = open, findItemRange(bak:lower(), open)
        if not be then return false end
    end

    local cs, ce = findHandlingItem(cur, hname)
    if not cs then return false end

    local newRaw = cur:sub(1, cs - 1) .. bak:sub(bs, be) .. cur:sub(ce + 1)
    if newRaw == cur then return true end

    local ok, wres = pcall(SaveResourceFile, s.resource, s.path, newRaw, -1)
    return ok and wres ~= false
end

-- ---------------------------------------------------------------- validação

local function sanitizeValues(values)
    local out = {}
    if type(values) ~= 'table' then return out end

    for _, f in ipairs(Config.Fields) do
        local n = tonumber(values[f.id])
        if n and n == n and n ~= math.huge and n ~= -math.huge then
            if n < f.min then n = f.min elseif n > f.max then n = f.max end
            if f.kind == 'int' then
                n = math.floor(n + 0.5)
            else
                n = math.floor(n * 1000000 + 0.5) / 1000000
            end
            out[f.id] = n
        end
    end

    if out.fTractionCurveMin and out.fTractionCurveMax and out.fTractionCurveMin > out.fTractionCurveMax then
        out.fTractionCurveMin = out.fTractionCurveMax
    end
    return out
end

local function cleanFlag(s, default)
    if type(s) == 'string' and #s >= 1 and #s <= 32 and s:match('^[%w_]+$') then return s end
    return default
end

local function sanitizeFlags(flags)
    flags = type(flags) == 'table' and flags or {}
    local d = Config.DefaultFlags
    return {
        modelFlags    = cleanFlag(flags.modelFlags, d.modelFlags),
        handlingFlags = cleanFlag(flags.handlingFlags, d.handlingFlags),
        damageFlags   = cleanFlag(flags.damageFlags, d.damageFlags),
        ai            = cleanFlag(flags.ai, d.ai),
        advancedFlags = cleanFlag(flags.advancedFlags, d.advancedFlags),
    }
end

local function cleanName(name)
    if type(name) ~= 'string' then return 'VEHICLE' end
    name = name:gsub('[^%w_%-]', ''):sub(1, 32):upper()
    if name == '' then return 'VEHICLE' end
    return name
end

local function cleanHash(hash)
    local n = tonumber(hash)
    if not n or n ~= n or n == math.huge or n == -math.huge then return nil end
    return string.format('%d', math.floor(n))
end

-- ---------------------------------------------------------------- recuperar do data/handling.meta

-- Lê <tag value="0.123000" /> de um bloco de handling (o arquivo é sempre comparado em
-- minúsculas: os resources escrevem handlingName/marca ora em maiúscula, ora em minúscula).
local function readValuesFromBlock(block)
    local low = block:lower()
    local out = {}

    for _, f in ipairs(Config.Fields) do
        local key = f.key:lower()
        if f.kind == 'vec' then
            local body = low:match('<' .. key .. '%s+([^>]-)/>') or low:match('<' .. key .. '%s+([^>]-)>')
            if body then
                local v = tonumber(body:match('%s' .. f.axis:lower() .. '%s*=%s*"([%-%+%.%d]+)"'))
                if v then out[f.id] = v end
            end
        else
            local v = tonumber(low:match('<' .. key .. '%s+value%s*=%s*"([%-%+%.%d]+)"'))
            if v then out[f.id] = v end
        end
    end

    return out
end

-- Chave do modelo igual à que o client usa: GetEntityModel devolve o hash como inteiro de
-- 32 bits COM sinal (ex.: TOROS = -1168952148), enquanto GetHashKey devolve sem sinal.
local function modelHashKey(name)
    local ok, h = pcall(GetHashKey, name)
    if not ok then return nil end

    local n = math.floor(tonumber(h) or 0)
    if n >= 4294967296 then n = n % 4294967296 end
    if n >= 2147483648 then n = n - 4294967296 end
    return string.format('%d', n)
end

-- Recupera tunes que existem só no data/handling.meta. Sem isto, um saves.json apagado (ou
-- meio gravado por uma queda do servidor) faria o FULLMEC subir com a lista vazia, e aí o
-- "forçar" não teria o que aplicar e o carro voltaria ao de fábrica depois do restart.
local function importFromMeta()
    local raw = LoadResourceFile(RES, 'data/handling.meta')
    if not raw or not raw:find('CHandlingDataMgr', 1, true) then return 0, 0 end

    local low = raw:lower()
    local found, imported, pos = 0, 0, 1

    while true do
        local s = low:find('<item%s+type%s*=%s*[\'"]chandlingdata[\'"]', pos)
        if not s then break end

        local _, ce = findItemRange(low, s)
        if not ce then break end

        local block = raw:sub(s, ce)
        pos = ce + 1

        local name = block:match('<handlingName>([^<]-)</handlingName>')
        name = name and name:gsub('%s+', ''):gsub('[^%w_%-]', '') or ''

        if name ~= '' and name:upper() ~= 'NULL' then
            found = found + 1
            local key = modelHashKey(name)
            if key and not saves[key] then
                local values = sanitizeValues(readValuesFromBlock(block))
                if next(values) ~= nil then
                    saves[key] = {
                        name = name:upper(),
                        -- o arquivo já é escrito pelo nome que o jogo lê: recupera como tal
                        handling = name:upper(),
                        values = values,
                        flags = readFlagsFromBlock(block),
                        sub = subClassFor(block, nil),
                        by = 'data/handling.meta',
                        source = nil,
                        at = os.date('%Y-%m-%d %H:%M'),
                    }
                    imported = imported + 1
                    print(('[fullmec] tune de %s recuperado do data/handling.meta'):format(name:upper()))
                end
            end
        end
    end

    if imported > 0 then persist() end
    return imported, found
end

-- ---------------------------------------------------------------- FORÇAR a handling editada

-- Um tune salvo por versão antiga marcou a moto como carro (a detecção de moto dependia de
-- uma única native). Nessa versão a aba Moto nem aparecia, então NENHUM campo de moto pode
-- ter sido editado por ele: os números que estão no tune são o fallback errado daquela versão.
-- Repõe pelos números reais do modelo antes de regravar qualquer arquivo.
local function repairBikeTunes()
    local n = 0
    for hash, e in pairs(saves) do
        if e.sub ~= 'CBikeHandlingData' then
            local ref = subRef('CBikeHandlingData', handlingNameFor(hash, e).name)
            if ref then
                for _, f in ipairs(SubFields.CBikeHandlingData or {}) do
                    local v = tonumber(ref[f.key])
                    if v ~= nil then e.values[f.id] = v end
                end
                e.sub = 'CBikeHandlingData'
                n = n + 1
                print(('[fullmec] %s: tune de moto salvo como carro — os campos da aba Moto foram repostos com os números reais de %s')
                    :format(e.name or '?', handlingNameFor(hash, e).name))
            end
        end
    end
    if n > 0 then persist() end
    return n
end

-- A passada completa de "usa a handling editada, não a de fábrica":
--   1) regrava data/handling.meta (override) a partir do saves.json;
--   2) reescreve a entrada de cada tune dentro do handling.meta do resource do carro;
--   3) reenvia o banco para todos os clients e manda reaplicarem nos carros do mapa.
-- Roda no start do servidor (Config.ForceAtBoot), no console (fullmec_force) e no
-- fullmec_persistir.
local function forcePass(who)
    if next(saves) == nil then
        return 'nenhum tune salvo neste servidor (nada para forçar)'
    end

    -- nomes re-resolvidos nesta passada: o índice de resources já está de pé aqui, então
    -- um carro addon pode ter o handlingId lido direto do vehicles.meta dele
    forgetHandlingNames()
    repairBikeTunes()

    local written, blocked, gtaCars, zeroWarn, onde = 0, {}, {}, {}, {}
    local mudou = false
    if Config.PatchSourceHandling ~= false then
        for hash, e in pairs(saves) do
            local hn = handlingNameFor(hash, e)
            local patched, why, kind, resName = saveHandlingAtSource(
                hn.name, e.values, e.flags, tuneSubClass(e, hn.name),
                e.source and { resource = e.source.resource, path = e.source.path })
            -- persisted só diz ONDE a linha mora. Se a escrita no arquivo do carro falhou
            -- (sandbox, arquivo sumiu), o override do FULLMEC volta a ser o único lugar que
            -- vale, então o tune entra nele de novo.
            local antesPersistia = e.persisted == true
            e.persisted = patched and true or nil
            if patched then
                -- sem registrar o lugar, isPersisted() não tem como conferir e o tune ficaria
                -- no override uma segunda vez com o mesmo <handlingName>
                e.source = {
                    resource = patched.resource,
                    path = patched.path,
                    backup = patched.backup,
                }
                mudou = true
            elseif antesPersistia then
                mudou = true
            end

            if patched then
                written = written + 1
                onde[#onde + 1] = ('%s -> linha gravada em %s/%s, fora do override do FULLMEC')
                    :format(hn.name, patched.resource, patched.path)
                for _, z in ipairs(patched.zeroed or {}) do
                    zeroWarn[#zeroWarn + 1] = ('%s %s'):format(hn.name, z)
                end
            elseif kind == 'blocked' then
                blocked[hn.name] = resName or '?'
                onde[#onde + 1] = ('%s -> BLOQUEADO em %s (a linha do arquivo do carro continua de fábrica)')
                    :format(hn.name, resName or '?')
            elseif kind == 'notfound' then
                gtaCars[#gtaCars + 1] = hn.name
                onde[#onde + 1] = ('%s -> carro do GTA: a handling dele fica no RPF (não existe arquivo para reescrever), '
                    .. 'então vale pelo %s/data/handling.meta'):format(hn.name, RES)
            end
            if hn.name ~= (e.name or '') then
                print(('[fullmec] %s: o jogo chama a handling deste modelo de %s (%s)')
                    :format(e.name or '?', hn.name, hn.why))
            end
        end
    else
        for hash, e in pairs(saves) do
            local hn = handlingNameFor(hash, e)
            gtaCars[#gtaCars + 1] = hn.name
            onde[#onde + 1] = ('%s -> PatchSourceHandling = false, vale pelo %s/data/handling.meta'):format(hn.name, RES)
        end
    end

    -- UMA entrada por carro: com os arquivos já reescritos, toda duplicata do mesmo
    -- <handlingName> é tirada dos outros resources (com backup antes), de propósito para não
    -- sobrar duas entradas e o jogo escolher uma por ordem de montagem. O que fica é a que
    -- está com os números do FULLMEC.
    local apagadas, travadas, sobrando
    if Config.DedupeHandling ~= false then
        apagadas, travadas, sobrando = dedupePass()
    end

    -- O override é regravado DEPOIS de saber o que já mora no arquivo do carro: é isso que
    -- evita a segunda entrada com o mesmo <handlingName> montada pelo jogo.
    if mudou then persist() end
    local skipped, metaOk = persistMeta()

    table.sort(onde)
    for _, l in ipairs(onde) do print('[fullmec] ' .. l) end
    for _, l in ipairs(apagadas or {}) do print('[fullmec] ' .. l) end
    for _, l in ipairs(travadas or {}) do print('[fullmec] ' .. l) end
    for _, l in ipairs(sobrando or {}) do print('[fullmec] ' .. l) end

    TriggerClientEvent('fullmec:syncAll', -1, savesPayload(), byHandlingPayload())
    TriggerClientEvent('fullmec:forceReapply', -1)

    local total = countKeys(saves)
    local nPersist = #(skipped or {})
    local parts = { ('%d tune(s) no servidor'):format(total) }
    if Config.WriteHandlingMeta ~= false then
        if metaOk then
            parts[#parts + 1] = ('data/handling.meta montada com %d entrada(s) de %d tune(s)%s'):format(
                total - nPersist, total,
                nPersist > 0 and (', %d gravado(s) no arquivo do próprio carro'):format(nPersist) or '')
        else
            parts[#parts + 1] = 'data/handling.meta NÃO regravada (sem permissão de escrita?)'
        end
    end
    if Config.PatchSourceHandling ~= false then
        parts[#parts + 1] = ('arquivo do carro addon reescrito: %d/%d'):format(written, total)
    end
    if #(apagadas or {}) > 0 then
        parts[#parts + 1] = ('%d duplicata(s) apagada(s), sobrou uma entrada por carro'):format(#apagadas)
    end
    if #(travadas or {}) > 0 then
        parts[#parts + 1] = ('%d duplicata(s) travada(s) (sem permissão de escrita)'):format(#travadas)
    end

    local msg = ('Forçado (%s): %s. Todos reaplicaram nos carros do mapa.'):format(
        who or 'manual', table.concat(parts, ' | '))

    -- Recursos que o FiveM não deixou escrever: é isto que faz a handling "voltar ao normal"
    -- depois do restart, porque o arquivo do carro continua com os números de fábrica.
    local byRes, names = {}, {}
    for name, res in pairs(blocked) do
        byRes[res] = byRes[res] or {}
        table.insert(byRes[res], name)
    end
    for res in pairs(byRes) do names[#names + 1] = res end
    table.sort(names)

    for _, res in ipairs(names) do
        local cars = byRes[res]
        table.sort(cars)
        print(('[fullmec] %s: escrita BLOQUEADA. Libere no server.cfg, ANTES dos ensure:')
            :format(table.concat(cars, ', ')))
        print(('    add_filesystem_permission %s write %s'):format(RES, res))
        msg = msg .. (' Travado em %s (cole "add_filesystem_permission %s write %s" no server.cfg).')
            :format(res, RES, res)
    end

    if #gtaCars > 0 then
        table.sort(gtaCars)
        msg = msg .. (' Carro(s) do GTA forçados pelo data/handling.meta do FULLMEC: %s.')
            :format(table.concat(gtaCars, ', '))
    end

    if #zeroWarn > 0 then
        msg = msg .. (' %d campo(s) entraram no arquivo como 0 porque o jogo não devolve a leitura desse campo: %s.')
            :format(#zeroWarn, table.concat(zeroWarn, '; '))
    end

    -- O arquivo em disco está certo, mas o jogo só lê o HANDLING_FILE no start do resource.
    msg = msg .. ' Confira o que o jogo montou com "fullmec_verificar".'

    return msg
end

-- ---------------------------------------------------------------- vehicles.meta e carcols.meta

-- Os dois arquivos que as abas novas abrem. O tipo é reconhecido pela TAG RAIZ (o nome do
-- arquivo varia demais entre packs), e o data_file declarado no manifest é sempre o primeiro
-- caminho tentado.
local KIND_META = {
    vehicles = {
        datafile = 'VEHICLE_METADATA_FILE', word = 'vehicle',
        root = 'cvehiclemodelinfo__initdatalist',
        rootClose = '</cvehiclemodelinfo__initdatalist>',
        defaults = { 'vehicles.meta', 'data/vehicles.meta', 'carcols/vehicles.meta', 'meta/vehicles.meta' },
        perItem = true,
    },
    carcols = {
        datafile = 'CARCOLS_FILE', word = 'carcols',
        root = 'cvehiclemodelinfovarglobal',
        rootClose = '</cvehiclemodelinfovarglobal>',
        defaults = { 'carcols.meta', 'data/carcols.meta', 'carcols/carcols.meta', 'meta/carcols.meta' },
        perItem = false,
    },
}

local kindFileCache = {}
local function findKindFile(res, kind)
    local key = kind .. '/' .. res
    local cached = kindFileCache[key]
    if cached ~= nil then return cached or nil end

    local spec = KIND_META[kind]
    local tried, seen = {}, {}
    local function add(p)
        p = tostring(p or ''):gsub('\\', '/'):gsub('^%./', '')
        if p ~= '' and not seen[p] then seen[p] = true tried[#tried + 1] = p end
    end

    for _, manifest in ipairs({ 'fxmanifest.lua', '__resource.lua' }) do
        local raw = LoadResourceFile(res, manifest)
        if raw then
            for p in raw:gmatch("data_file%s*[\"']" .. spec.datafile .. "[\"']%s*[\"']([^\"']+)[\"']") do add(p) end
            for p in raw:gmatch("[\"']([^\"']+%.[Mm][Ee][Tt][Aa])[\"']") do
                if p:lower():find(spec.word, 1, true) then add(p) end
            end
            for p in raw:gmatch("[\"']([^\"']+%.[Xx][Mm][Ll])[\"']") do
                if p:lower():find(spec.word, 1, true) then add(p) end
            end
            break
        end
    end
    for _, p in ipairs(spec.defaults) do add(p) end

    for _, p in ipairs(tried) do
        local raw = LoadResourceFile(res, p)
        if raw and raw:lower():find(spec.root, 1, true) then
            kindFileCache[key] = p
            return p
        end
    end

    kindFileCache[key] = false
    return nil
end

-- ---------------------------------------------------------------- índice real dos veículos
-- Varre o vehicles.meta de todo resource INICIADO e monta a ficha do carro direto do arquivo
-- que o jogo lê: o NOME DE SPAWN (<modelName>), a handling que o jogo procura (<handlingId>)
-- e o resource dono.
-- Por que isto existe: o nome do painel vinha de GetDisplayNameFromVehicleModel (o gameName),
-- e o jogo corta esse nome em 11 caracteres -- GALLARDOJOMC aparecia como "GALLARDOJOM". E a
-- handling era adivinhada pelo nome do painel, que é justamente o que quebra quando o pack
-- renomeia o modelo (foi o 9/11 21:47 deste servidor: CBR15 -> CBRJOMC deixou três tunos sem
-- dono e um <handlingName> no override que nenhum carro lê).
local VEH = nil              -- [hash] = { model = 'GALLARDOJOMC', handling = 'LGALLARDOLB', res = 'JOMCVEHICLES' }
local VEH_BY_HANDLING = nil  -- [HANDLING] = { [hash] = nome do modelo }
local VEH_DUP = nil          -- [hash] = { res1, res2, ... } mesmo modelo montado por mais de um resource
local vehIndexAt = 0
local indexingVeh = false

local function parseVehicleMeta(text, res)
    local low = text:lower()
    local added = 0
    local pos = 1

    while true do
        -- SEM o plain=true aqui: %s* é padrão de Lua, e com plain o find procuraria o texto
        -- literal "%s" e nunca casava <modelName>.
        local s = low:find('<modelname%s*>', pos)
        if not s then break end
        pos = s + 1

        local model = string.upper(low:match('<modelname%s*>([^<]-)</modelname>', s) or ''):gsub('%s+', '')
        -- o handlingId do MESMO item: procura só até o próximo <modelName>, senão um item
        -- sem handlingId engole o handlingId do vizinho
        local nextModel = low:find('<modelname%s*>', s + 1) or (#low + 1)
        local handling = nil
        local hs = low:find('<handlingid%s*>', s)
        if hs and hs < nextModel then
            local hid = string.upper(low:match('<handlingid%s*>([^<]-)</handlingid>', hs) or ''):gsub('%s+', '')
            if hid ~= '' and hid ~= 'NULL' then handling = hid end
        end

        if model ~= '' and model ~= 'NULL' then
            local hash = modelHashKey(model)
            if hash then
                local antes = VEH[hash]
                if antes and antes.res ~= res then
                    local d = VEH_DUP[hash] or {}
                    d[#d + 1] = antes.res
                    d[#d + 1] = res
                    VEH_DUP[hash] = d
                end
                VEH[hash] = { model = model, handling = handling, res = res }
                if handling then
                    local t = VEH_BY_HANDLING[handling]
                    if not t then
                        t = {}
                        VEH_BY_HANDLING[handling] = t
                    end
                    t[hash] = model
                end
                added = added + 1
            end
        end
    end

    return added
end

local function buildVehicleIndex()
    if indexingVeh then return end
    indexingVeh = true

    -- o cache de caminho por resource vale para os dois índices; para vehicles.meta é
    -- melhor reler, porque pack novo/renomeado entra com o FULLMEC já rodando
    for k in pairs(kindFileCache) do
        if k:sub(1, 9) == 'vehicles/' then kindFileCache[k] = nil end
    end

    VEH, VEH_BY_HANDLING, VEH_DUP = {}, {}, {}
    local files, cars = 0, 0
    local total = GetNumResources() or 0

    for i = 0, total - 1 do
        local res = GetResourceByFindIndex(i)
        if res and resourceStarted(res) then
            local path = findKindFile(res, 'vehicles')
            if path then
                local raw = LoadResourceFile(res, path)
                if raw then
                    local n = parseVehicleMeta(raw, res)
                    if n > 0 then
                        files = files + 1
                        cars = cars + n
                    end
                end
            end
        end
        if i % 20 == 19 then Wait(0) end
    end

    vehIndexAt = GetGameTimer()
    indexingVeh = false

    print(('[fullmec] índice de veículos: %d modelo(s) em %d vehicles.meta montado(s)')
        :format(cars, files))
    local dup = countKeys(VEH_DUP or {})
    if dup > 0 then
        print(('[fullmec] %d modelo(s) definido(s) em mais de um resource: o jogo monta um só. '
            .. 'Use fullmec_duplicatas'):format(dup))
    end

    -- O índice sabe mais que o cache: um carro pode ter tido o handlingId lido pelo nome de
    -- painel antes de a varredura existir. Sem limpar, o nome velho ficaria preso o boot todo.
    if forgetHandlingNames then forgetHandlingNames() end
end

local function vehIndex()
    if not VEH then
        CreateThread(buildVehicleIndex)
        return nil
    end
    return VEH
end

-- Resource cujo vehicles.meta pede este handlingId (o dono do carro).
local function ownerResOfHandling(handlingName)
    if not VEH then return nil end
    for _, rec in pairs(VEH) do
        if rec.handling == handlingName then return rec.res end
    end
    return nil
end

-- ---------------------------------------------------------------- uma entrada por carro
-- Todo arquivo de resource INICIADO que define este <handlingName>. O FULLMEC usa isto para
-- cumprir a regra que o jogo não garante sozinho: existe UMA entrada por nome, e ela é a do
-- FULLMEC. Duplicata é apagada dos outros arquivos (com backup antes), nunca a que sobra.
local function handlingFilesOf(handlingName)
    local out, seen = {}, {}
    local function push(res, path)
        if res == RES or type(res) ~= 'string' or type(path) ~= 'string' then return end
        local k = res .. '/' .. path
        if not seen[k] then
            seen[k] = true
            out[#out + 1] = { resource = res, path = path }
        end
    end

    local hit = sourceIndex and sourceIndex[handlingName]
    if hit then push(hit.resource, hit.path) end
    for _, h in ipairs(sourceDups and sourceDups[handlingName] or {}) do push(h.resource, h.path) end
    return out
end

-- Cópia do arquivo de fábrica em BACKUPS, uma vez e nunca por cima (mesma regra do Salvar).
local function backupFileOf(res, path)
    local backupPath = safeBackupPath(res, path)
    if LoadResourceFile(RES, backupPath) then return backupPath end

    local velho = OLD_BACKUP_DIR .. '/' .. (backupPath:match('^[^/]+/(.+)$') or backupPath)
    local deOnde = LoadResourceFile(RES, velho)
    local ok, wres = pcall(SaveResourceFile, RES, backupPath, deOnde or LoadResourceFile(res, path), -1)
    if not ok or wres == false then return nil, ('não consegui guardar o backup em %s'):format(backupPath) end
    print(('[fullmec] backup de %s/%s guardado em %s'):format(res, path, backupPath))
    return backupPath
end

-- Tira UMA entrada <Item type="CHandlingData"> do arquivo, pelo <handlingName>.
-- Nada é gravado sem o arquivo continuar válido: tag raiz no lugar e <Item> equilibrado.
local function removeHandlingItem(res, path, handlingName)
    local raw = LoadResourceFile(res, path)
    if not raw then return nil, 'não consegui ler o arquivo' end

    local s, e = findHandlingItem(raw, handlingName)
    if not s then return nil, 'notfound' end

    -- corta desde a quebra de linha ANTES do <Item> até o </Item>: sobra a linha seguinte
    -- intacta e não fica linha em branco nem duas tags coladas
    local pre = raw:sub(1, s - 1)
    local nl = pre:find('\r?\n[ \t]*$')
    local from = nl or s
    local novo = raw:sub(1, from - 1) .. raw:sub(e + 1)

    local low = novo:lower()
    if not low:find('<chandlingdatamgr', 1, true) then return nil, 'sumiu a tag raiz' end
    local abertas = select(2, low:gsub('<item', '')) - select(2, low:gsub('<item[^>]-/>', ''))
    local fechadas = select(2, low:gsub('</item>', ''))
    if abertas ~= fechadas then
        return nil, ('<Item> ficaria desequilibrado (%d abertas x %d fechadas)'):format(abertas, fechadas)
    end
    if findHandlingItem(novo, handlingName) then return nil, 'a entrada continuou lá' end

    local backupPath, bwhy = backupFileOf(res, path)
    if not backupPath then return nil, bwhy end

    local ok, wres = pcall(SaveResourceFile, res, path, novo, -1)
    if not ok or wres == false then
        return nil, ('escrita bloqueada: cole "add_filesystem_permission %s write %s" no server.cfg'):format(RES, res)
    end

    -- o índice tem que parar de dizer que este arquivo define o nome, senão a próxima
    -- passada tenta apagar de novo (e o fullmec_duplicatas mente)
    if sourceIndex and sourceIndex[handlingName]
        and sourceIndex[handlingName].resource == res and sourceIndex[handlingName].path == path then
        sourceIndex[handlingName] = nil
    end
    if sourceDups then
        local lista = sourceDups[handlingName]
        if lista then
            for i = #lista, 1, -1 do
                if lista[i].resource == res and lista[i].path == path then table.remove(lista, i) end
            end
            if #lista < 2 then sourceDups[handlingName] = nil end
        end
    end

    return true, backupPath
end

-- Apaga toda duplicata da handling de cada carro tunado e deixa uma só entrada valendo:
-- a que tem os números do FULLMEC (o arquivo do carro, se ele pôde ser escrito; se não
-- pôde, o data/handling.meta do próprio FULLMEC).
dedupePass = function()
    local apagadas, travadas, sobrando = {}, {}, {}

    for hash, e in pairs(saves) do
        local name = handlingNameFor(hash, e).name
        local files = handlingFilesOf(name)

        if #files > 0 then
            -- qual arquivo fica: o que acabou de receber o tune; senão o do resource dono
            -- do carro; senão o primeiro (e o tune está no override do FULLMEC de qualquer jeito)
            local keep
            if isPersisted(e) and e.source then
                keep = ('%s/%s'):format(e.source.resource, e.source.path)
            end
            if not keep then
                local own = ownerResOfHandling(name)
                for _, f in ipairs(files) do
                    if f.resource == own then keep = ('%s/%s'):format(f.resource, f.path) break end
                end
            end
            if not keep then keep = ('%s/%s'):format(files[1].resource, files[1].path) end

            for _, f in ipairs(files) do
                local key = ('%s/%s'):format(f.resource, f.path)
                if key ~= keep then
                    local ok, why = removeHandlingItem(f.resource, f.path, name)
                    if ok then
                        apagadas[#apagadas + 1] = ('%s: duplicata tirada de %s (sobrou %s)')
                            :format(name, key, keep)
                    else
                        travadas[#travadas + 1] = ('%s: %s continua com a entrada em %s (%s)')
                            :format(name, keep, key, tostring(why))
                    end
                end
            end

            -- o nome ainda existe em mais de um arquivo? então a "uma entrada só" não fechou
            local depois = handlingFilesOf(name)
            if #depois > 0 and not isPersisted(e) then
                sobrando[#sobrando + 1] = ('%s: o tune está no override do FULLMEC e %s também tem a entrada '
                    .. '-> o jogo monta uma só, por ordem de resource')
                    :format(name, ('%s/%s'):format(depois[1].resource, depois[1].path))
            end
        end
    end

    return apagadas, travadas, sobrando
end

CreateThread(function()
    Wait(2500)
    buildVehicleIndex()
end)

-- Um nome PARECIDO com o do tune é a prova de renomeação (CBR15 -> CBRJOMC; HDIRON883 carrega
-- o IRON883 do pack dentro do nome). Sem vizinho, não estar no índice do disco quer dizer só
-- "é carro do GTA, o vehicles.meta dele mora no RPF" -- e isso não é conflito nenhum.
local function nearName(name)
    if type(name) ~= 'string' or #name < 4 then return nil end

    local function testa(cand)
        if cand == name or type(cand) ~= 'string' or #cand < 4 then return false end
        if name:find(cand, 1, true) or cand:find(name, 1, true) then return true end
        local p = 0
        for i = 1, math.min(#name, #cand) do
            if name:sub(i, i) == cand:sub(i, i) then p = p + 1 else break end
        end
        return p >= 3
    end

    for cand in pairs(VEH_BY_HANDLING or {}) do if testa(cand) then return cand end end
    for cand in pairs(sourceIndex or {}) do if testa(cand) then return cand end end
    return nil
end

-- O resumo do que está brigando. É a resposta de "salvei e não valeu" sem adivinhação: cada
-- linha diz ONDE a handling mora e por que o jogo não está usando a que você editou.
local function conflictReport()
    local lines = {}

    -- nomes definidos em ARQUIVO DE CARRO (resources montados) e, à parte, os do override
    local doCarro = {}
    for name in pairs(sourceIndex or {}) do doCarro[name] = true end
    local noOverride = {}
    local own = LoadResourceFile(RES, 'data/handling.meta')
    if own then
        local low = own:lower()
        for n in low:gmatch('<handlingname%s*>([^<]-)</handlingname>') do
            noOverride[string.upper((n:gsub('%s+', '')))] = true
        end
    end

    -- 1) tune que escreve um nome que nenhum carro do disco pede. ISTO SÓ É CONFLITO quando
    -- existe no disco um nome parecido (renomeação de pack): BATI, SANCHEZ e INFERNUS são
    -- carros do GTA, cujo vehicles.meta mora no RPF do jogo -- não estar no índice do disco
    -- não prova nada sobre eles, e gritar "letra morta" aqui seria erro de relatório.
    for hash, e in pairs(saves) do
        local name = handlingNameFor(hash, e).name
        local pedem = VEH_BY_HANDLING and VEH_BY_HANDLING[name] or nil
        if type(pedem) ~= 'table' or next(pedem) == nil then
            local vizinho = nearName(name)
            if vizinho then
                lines[#lines + 1] = ('LETRA MORTA: o tune de %s escreve <handlingName>%s</handlingName>, que nenhum '
                    .. 'carro pede, e existe %s no servidor -> o modelo foi renomeado? Ponha %s = %s em '
                    .. 'Config.HandlingNames.'):format(tostring(e.name or hash), name, vizinho, name, vizinho)
            end
        end
    end

    -- 2) carro que pede o PRÓPRIO NOME como handling e não tem entrada nenhuma com ele.
    -- Só esse caso é reportado: handlingId apontando para um nome vanilla (AKUMA, BIKE) é
    -- escolha do autor do pack e o nome mora no RPF do jogo, não no disco.
    local orfaos = {}
    for _, rec in pairs(VEH or {}) do
        local h = rec.handling
        if h and h == rec.model and not doCarro[h] and not orfaos[h] then
            orfaos[h] = rec.res
        end
    end
    for h, res in pairs(orfaos) do
        if noOverride[h] then
            lines[#lines + 1] = ('ENTRADA SÓ NO FULLMEC: o vehicles.meta de %s pede <handlingId>%s</handlingId>, '
                .. 'o handling.meta do pack não tem essa entrada e quem cobriu o buraco foi o override do '
                .. 'FULLMEC. O conserto de verdade é renomear a entrada do pack para %s (o pack tem o nome '
                .. 'parecido, mas o carro não procura o nome parecido).'):format(res, h, h)
        else
            lines[#lines + 1] = ('SEM ENTRADA: o vehicles.meta de %s pede <handlingId>%s</handlingId> e nenhum '
                .. 'handling.meta deste servidor tem esse nome -> esse carro roda com a handling de fallback '
                .. 'do jogo, não com a do pack.'):format(res, h)
        end
    end

    -- 3) duplicata: o mesmo nome definido em dois resources montados
    for name, lista in pairs(sourceDups or {}) do
        local onde = {}
        for _, hit in ipairs(lista) do onde[#onde + 1] = ('%s/%s'):format(hit.resource, hit.path) end
        table.sort(onde)
        lines[#lines + 1] = ('DUPLICATA: %s existe em %s -> o jogo monta UMA entrada e fica com a ordem de '
            .. 'resource. fullmec_persistir (ou o Salvar com Config.DedupeHandling) apaga as outras.')
            :format(name, table.concat(onde, ' + '))
    end

    -- 4) o mesmo MODELO definido por dois resources diferentes
    for hash, lista in pairs(VEH_DUP or {}) do
        local m = (VEH and VEH[hash] and VEH[hash].model) or hash
        lines[#lines + 1] = ('MODELO EM 2 RESOURCES: %s (%s) vem de %s -> um dos dois vence no jogo.')
            :format(m, hash, table.concat(lista, ' + '))
    end

    table.sort(lines)
    return lines
end

-- Acha o <Item> cujo <modelName> é o carro. Bate pelo HASH do nome (é como o jogo compara),
-- então wrdefbm / WRDEFBM / Wrdefbm servem, e um display name "bonito" não engana.
local function findModelItem(text, hashStr, name)
    local low = text:lower()
    local want = type(name) == 'string' and name:upper():gsub('%s+', '') or nil
    local h = tonumber(hashStr)
    local wantHash = h and string.format('%d', math.floor(h)) or tostring(hashStr)
    local pos = 1

    while true do
        -- <item[%s/>] também pega a abertura com atributo (<Item type="CCarModelInfo">)
        local s = low:find('<item[%s/>]', pos)
        if not s then return nil end

        local _, ce = findItemRange(low, s)
        if not ce then return nil end

        local block = text:sub(s, ce)
        local mn = block:match('<modelName>([^<]-)</modelName>')
        if mn then
            mn = mn:gsub('%s+', '')
            if mn ~= '' and (modelHashKey(mn) == wantHash or (want and mn:upper() == want)) then
                return s, ce, mn
            end
        end

        pos = ce + 1
    end
end

-- Resource que pertence ao carro: o mesmo que tem a handling dele (os packs põem tudo junto).
local function resourceOfCar(hashStr, name)
    local hit = findSource(name)
    if hit then return hit.resource end

    -- carro sem handling em resource nenhum: procura o vehicles.meta pelo hash em todo lugar
    local total = GetNumResources() or 0
    for i = 0, total - 1 do
        local res = GetResourceByFindIndex(i)
        if res and res ~= RES then
            local path = findKindFile(res, 'vehicles')
            if path then
                local raw = LoadResourceFile(res, path)
                if raw and findModelItem(raw, hashStr, name) then return res end
            end
        end
    end
end

-- ---------------------------------------------------------------- NOME EFETIVO DA HANDLING

-- O jogo NÃO procura a handling pelo nome que aparece no painel: ele procura pelo
-- <handlingId> escrito no vehicles.meta do modelo. GetDisplayNameFromVehicleModel devolve o
-- gameName, e os dois são diferentes em vários carros. O Sanchez é o caso real deste
-- servidor: o painel mostra SANCHEZ01, o vehicles.meta dele diz <handlingId>SANCHEZ</handlingId>.
-- Um override escrito <handlingName>SANCHEZ01</handlingName> não é lido por carro nenhum:
-- o menu mostra o valor, o arquivo é regravado, e depois de reiniciar o carro volta ao de
-- fábrica. Esta função devolve o nome que o jogo realmente consulta.
local HANDLING_NAME = {}

local function handlingIdFromMeta(hash, name)
    -- sem o índice montado, resourceOfCar chamaria buildIndex (que tem Wait) fora de uma
    -- thread. No boot o nome sai da regra do hash/client e o forcePass refaz com o índice.
    if not sourceIndex then return nil end

    local ok, res = pcall(resourceOfCar, hash, name)
    if not ok or type(res) ~= 'string' then return nil end

    local path = findKindFile(res, 'vehicles')
    if not path then return nil end

    local raw = LoadResourceFile(res, path)
    if not raw then return nil end

    local s, e = findModelItem(raw, hash, name)
    if not s then return nil end

    local id = raw:sub(s, e):match('<handlingId>([^<]-)</handlingId>')
    if type(id) ~= 'string' then return nil end
    id = string.upper(id:gsub('%s+', ''))
    if id == '' or id == 'NULL' then return nil end
    return id, res
end

handlingNameFor = function(hash, entry)
    hash = tostring(hash)
    local cached = HANDLING_NAME[hash]
    if cached then return cached end

    local reported = string.upper(tostring(entry and entry.name or ''):gsub('%s+', ''))
    local out = { name = reported, why = 'nome que o painel mostra' }

    local map = type(Config.HandlingNames) == 'table' and Config.HandlingNames or nil
    local manual = map and (map[hash] or (reported ~= '' and map[reported] or nil))

    if type(manual) == 'string' and manual:gsub('%s+', '') ~= '' then
        -- 1) correção manual do admin: manda em tudo
        out = { name = string.upper(manual:gsub('%s+', '')), why = 'Config.HandlingNames' }
    else
        local rec = VEH and VEH[hash]
        if rec and rec.handling then
            -- 2) o índice de veículos: o <handlingId> do vehicles.meta de todo resource
            -- montado. É exato e não depende do nome de painel -- que o jogo corta em 11
            -- caracteres (GALLARDOJOMC vira GALLARDOJOM antes de chegar aqui).
            out = { name = rec.handling, why = ('<handlingId> do vehicles.meta de %s'):format(rec.res) }
        else
            -- 3) reserva: lê o vehicles.meta deste carro agora (índice ainda não montado,
            -- ou o modelo não está em vehicles.meta nenhum = carro do GTA)
            local id, res = handlingIdFromMeta(hash, reported)
            if id then
                out = { name = id, why = ('handlingId do vehicles.meta de %s'):format(res) }
            else
                local hint = type(entry) == 'table' and entry.handling or nil
                if type(hint) == 'string' and hint:gsub('%s+', '') ~= '' then
                    -- 4) o client já conferiu o hash do modelo com o nome dele
                    out = { name = string.upper(hint:gsub('%s+', '')), why = 'hash do modelo conferido no client' }
                else
                    -- 5) candidatos do nome de exibição, aceitos só quando o hash bate com o
                    --    hash do veículo (SANCHEZ01 -> sanchez -> SANCHEZ)
                    local seen = {}
                    for _, c in ipairs({ reported, (reported:gsub('0+$', '')), (reported:gsub('%d+$', '')) }) do
                        if c ~= '' and not seen[c] then
                            seen[c] = true
                            if modelHashKey(c) == hash then
                                out = { name = c, why = 'nome do modelo confirmado pelo hash' }
                                break
                            end
                        end
                    end
                end
            end
        end
    end

    HANDLING_NAME[hash] = out
    return out
end

-- Alguém acabou de mexer no vehicles.meta deste carro: o handlingId pode ter mudado.
forgetHandlingNames = function(hash)
    if hash ~= nil then HANDLING_NAME[tostring(hash)] = nil else HANDLING_NAME = {} end
end

-- ---------------------------------------------------------------- o que vai para o client
-- O client não lê arquivo de resource (só o servidor lê), então a ficha do carro e a lista de
-- "quem mais usa esta handling" vêm daqui. As duas juntas são pequenas: só os tunos salvos e
-- só os nomes de handling que têm tune.
--   savesPayload    = os tunes com o <handlingName> já resolvido (entry.handling), para o
--                     client casar por handling sem adivinhar nome;
--   byHandlingPayload = [HANDLING] = { hash do modelo, ... } de todo carro cujo vehicles.meta
--                     pede aquela handling. É isto que faz o tune valer para QUALQUER carro
--                     in-game que use a mesma handling, não apenas o modelo do save.
savesPayload = function()
    local out = {}
    for hash, e in pairs(saves) do
        local c = {}
        for k, v in pairs(e) do c[k] = v end
        c.handling = handlingNameFor(hash, e).name
        out[hash] = c
    end
    return out
end

-- Todo modelo cujo vehicles.meta pede esta handling. Devolve a lista ordenada de hashes.
local function modelsOfHandling(name)
    local modelos = type(name) == 'string' and VEH_BY_HANDLING and VEH_BY_HANDLING[name] or nil
    if type(modelos) ~= 'table' then return nil end
    local lista = {}
    for h in pairs(modelos) do lista[#lista + 1] = h end
    table.sort(lista)
    if #lista == 0 then return nil end
    return lista
end

byHandlingPayload = function()
    local out = {}
    for hash, e in pairs(saves) do
        local name = handlingNameFor(hash, e).name
        local lista = modelsOfHandling(name)
        if lista then out[name] = lista end
    end
    return out
end

-- Ficha de um carro específico, para o topo do painel mostrar o NOME DE SPAWN inteiro.
spawnOf = function(hash)
    local rec = type(hash) == 'string' and VEH and VEH[hash] or nil
    if not rec then return nil end
    return { model = rec.model, handling = rec.handling, res = rec.res }
end

-- Um único arquivo com o item de handling original de cada modelo; não copia o
-- handling.meta completo nem cria uma definição ativa dentro do resource FULLMEC.
vehicleHandlingBackupPath = function(hash)
    local key = tostring(hash or ''):gsub('[^%w%-]', '_')
    if key == '' then return nil end
    local rec = type(VEH) == 'table' and VEH[key] or nil
    local name = rec and rec.model or nil
    if not name then
        local entry = saves[key]
        name = entry and entry.name or nil
    end
    name = tostring(name or ''):gsub('[^%w_%-]', ''):sub(1, 32):upper()
    if name == '' then return nil end
    return BACKUP_DIR .. '/' .. name .. '.meta'
end

ensureVehicleHandlingBackup = function(hash, model, handlingName, resource, path, currentBlock, existingBackup)
    local rec = type(hash) == 'string' and VEH and VEH[hash] or nil
    local label = rec and rec.model or tostring(model or '')
    label = label:gsub('[^%w_%-]', ''):sub(1, 32):upper()
    local backupPath = (type(existingBackup) == 'string' and relativeMetaPath(existingBackup))
        or (label ~= '' and (BACKUP_DIR .. '/' .. label .. '.meta'))
    if not backupPath then return nil, 'hash de veículo inválido para criar o backup' end
    local previous = LoadResourceFile(RES, backupPath)
    if previous and findHandlingItem(previous, handlingName) then return backupPath end

    -- Migra o backup antigo, que era o arquivo completo do resource, para um arquivo
    -- individual deste carro. Só a entrada original é copiada para BACKUPS.
    if type(existingBackup) == 'string' then
        local old = LoadResourceFile(RES, existingBackup)
        local s, e = old and findHandlingItem(old, handlingName)
        if s and e then
            local ok, result = pcall(SaveResourceFile, RES, backupPath, old:sub(s, e) .. '\n', -1)
            if ok and result ~= false then return backupPath end
        end
    end

    local ok, result = pcall(SaveResourceFile, RES, backupPath, currentBlock .. '\n', -1)
    if not ok or result == false then
        return nil, ('não consegui salvar a entrada original de %s em %s'):format(model, backupPath)
    end
    print(('[fullmec] backup original de %s guardado em %s'):format(model, backupPath))
    return backupPath
end

-- Validação mínima antes de escrever um .meta do jogo: tamanho, tag raiz e equilíbrio de
-- <Item>. Um arquivo quebrado aqui não só derruba o carro: derruba o resource inteiro.
local function metaLooksValid(text, spec, minBytes)
    local n = #text
    if n < (minBytes or 40) then return false, 'texto vazio demais para ser um .meta' end
    if n > 4000000 then return false, 'texto grande demais (4 MB)' end

    local low = text:lower()
    if not low:find(spec.root, 1, true) then return false, ('sumiu a tag de abertura (%s)'):format(spec.root) end
    if not low:find(spec.rootClose, 1, true) then return false, ('sumiu a tag de fechamento (%s)'):format(spec.rootClose) end

    -- <Item> pode abrir com atributo e pode ser auto-fechada (<Item .../>) — essa não tem par.
    local total = select(2, low:gsub('<item', ''))
    local selfc = select(2, low:gsub('<item[^>]-/>', ''))
    local close = select(2, low:gsub('</item>', ''))
    if total - selfc ~= close then
        return false, ('tags Item desequilibradas: %d abertas, %d fechadas'):format(total - selfc, close)
    end
    return true
end

-- Número da linha onde cai uma posição do texto (só para a informação da aba).
local function countLines(text, pos)
    local n = 1
    local _, hits = text:sub(1, pos - 1):gsub('\n', '')
    return n + hits
end

-- O que a aba pede: { ok, kind, resource, path, mode, text, info } ou { ok=false, why }
local function metaRead(kind, hashStr, name)
    local spec = KIND_META[kind]
    if not spec then return { ok = false, why = 'tipo de arquivo desconhecido' } end

    local res = resourceOfCar(hashStr, name)
    if not res then
        return {
            ok = false,
            why = ('não achei %s.meta deste carro em resource nenhum. Carro original do GTA tem esse arquivo dentro do RPF do jogo, e RPF não é editável: o jeito é criar um resource addon para ele.')
                :format(kind),
        }
    end

    local path = findKindFile(res, kind)
    if not path then
        return { ok = false, why = ('o resource %s não tem %s.meta (procurado no manifest e nos nomes comuns)'):format(res, kind) }
    end

    local raw = LoadResourceFile(res, path)
    if not raw then return { ok = false, why = ('não consegui ler %s/%s'):format(res, path) } end

    if spec.perItem then
        local s, e, mn = findModelItem(raw, hashStr, name)
        if not s then
            return { ok = false, why = ('%s/%s não tem a entrada do modelo %s'):format(res, path, name or hashStr) }
        end
        return {
            ok = true, kind = kind, resource = res, path = path, mode = 'item',
            text = raw:sub(s, e), modelName = mn,
            info = ('entrada do carro em %s/%s (linha %d do arquivo)'):format(res, path, countLines(raw, s)),
        }
    end

    return {
        ok = true, kind = kind, resource = res, path = path, mode = 'file',
        text = raw,
        info = ('arquivo inteiro de %s/%s — o carcols.meta é do pack, não de um carro só'):format(res, path),
    }
end

local function metaWrite(kind, hashStr, name, text)
    local spec = KIND_META[kind]
    if not spec then return false, 'tipo de arquivo desconhecido' end
    if type(text) ~= 'string' then return false, 'texto inválido' end

    local read = metaRead(kind, hashStr, name)
    if not read.ok then return false, read.why end

    local raw = LoadResourceFile(read.resource, read.path)
    if not raw then return false, ('não consegui reler %s/%s'):format(read.resource, read.path) end

    local newRaw, checkText
    if read.mode == 'item' then
        local s, e = findModelItem(raw, hashStr, name)
        if not s then return false, 'a entrada sumiu do arquivo desde a leitura' end
        if not text:lower():find('<modelname%s*>', 1) then
            return false, 'o texto não tem <modelName> — isto aqui não é uma entrada de vehicles.meta'
        end
        newRaw = raw:sub(1, s - 1) .. text .. raw:sub(e + 1)
        checkText = newRaw
    else
        newRaw = text
        checkText = text
    end

    local ok, why = metaLooksValid(checkText, spec, #raw * 0.4)
    if not ok then return false, ('arquivo rejeitado antes de gravar: %s'):format(why) end

    local backupPath = safeBackupPath(read.resource, read.path)
    if not LoadResourceFile(RES, backupPath) then
        local bok, bres = pcall(SaveResourceFile, RES, backupPath, raw, -1)
        if not bok or bres == false then
            return false, ('não consegui guardar o backup em %s (nada foi gravado)'):format(backupPath)
        end
        print(('[fullmec] backup de %s/%s guardado em %s'):format(read.resource, read.path, backupPath))
    end

    if newRaw == raw then
        return true, ('%s/%s já estava exatamente assim (nada gravado).'):format(read.resource, read.path), read
    end

    local wok, wres = pcall(SaveResourceFile, read.resource, read.path, newRaw, -1)
    if not wok or wres == false then
        return false, ('escrita em %s/%s bloqueada pelo FiveM. Libere no server.cfg, ANTES dos ensure: add_filesystem_permission %s write %s')
            :format(read.resource, read.path, RES, read.resource), read
    end

    print(('[fullmec] %s/%s reescrito pelo FULLMEC (%s)'):format(read.resource, read.path, kind))
    if kind == 'vehicle' then forgetHandlingNames(hashStr) end
    return true, ('Gravado em %s/%s. Backup do original em %s. Reinicie o resource %s para os clients baixarem o arquivo novo.')
        :format(read.resource, read.path, backupPath, read.resource), read
end

-- ---------------------------------------------------------------- eventos

RegisterNetEvent('fullmec:requestOpen', function(hash)
    local src = source
    local p = permOf(src)
    if not p.ok then
        TriggerClientEvent('fullmec:notify', src,
            ('~r~FULLMEC:~s~ você não tem permissão. Vale: %s.'):format(permHint()))
        print(('[fullmec] acesso negado para %s (id %s). Identificadores: %s'):format(
            GetPlayerName(src) or '?', src, table.concat(GetPlayerIdentifiers(src), ', ')))
        return
    end

    TriggerClientEvent('fullmec:open', src, {
        canManage = p.manage == true,
        access = p.manage and accessPayload() or nil,
        rank = p.rank,
        rankLabel = labelOf(p.rank),
        via = p.via,
        -- o nome que o painel mostra: o servidor lê o vehicles.meta, o client só sabe o hash
        spawn = spawnOf(type(hash) == 'string' and hash or nil),
    })
end)

RegisterNetEvent('fullmec:requestSaves', function()
    TriggerClientEvent('fullmec:syncAll', source, savesPayload(), byHandlingPayload())
end)

-- (o botão "Forçar no servidor" saiu do menu na 1.24: o Salvar já grava no arquivo do carro
-- e o start do servidor refaz tudo sozinho. O console `fullmec_force` cobre o caso raro.)

-- Abas vehicles.meta / carcols.meta: ler o arquivo do pack do carro e gravar a edição.
RegisterNetEvent('fullmec:metaGet', function(kind, hash)
    local src = source
    if not KIND_META[kind] then return end
    if not canManage(src) then
        TriggerClientEvent('fullmec:metaData', src, kind, {
            ok = false,
            why = ('Estas abas são da gerência (nível até %d). Você está no nível %s.'):format(MIN_MANAGE, tostring(permOf(src).rank or 'nenhum')),
        })
        return
    end

    hash = cleanHash(hash)
    if not hash then
        TriggerClientEvent('fullmec:metaData', src, kind, { ok = false, why = 'Veículo inválido.' })
        return
    end

    CreateThread(function()
        local name = saves[hash] and saves[hash].name or nil
        local res = metaRead(kind, hash, name)
        TriggerClientEvent('fullmec:metaData', src, kind, res)
        if not res.ok then
            print(('[fullmec] %s pediu %s.meta e não deu: %s'):format(GetPlayerName(src) or src, kind, tostring(res.why)))
        end
    end)
end)

RegisterNetEvent('fullmec:metaSave', function(kind, hash, text)
    local src = source
    if not KIND_META[kind] then return end
    if not canManage(src) then
        TriggerClientEvent('fullmec:saveResult', src, false,
            ('Só a gerência (nível até %d) grava no arquivo do pack.'):format(MIN_MANAGE))
        return
    end

    hash = cleanHash(hash)
    if not hash then
        TriggerClientEvent('fullmec:saveResult', src, false, 'Veículo inválido.')
        return
    end
    if type(text) ~= 'string' then
        TriggerClientEvent('fullmec:saveResult', src, false, 'Texto inválido.')
        return
    end

    CreateThread(function()
        local name = saves[hash] and saves[hash].name or nil
        local ok, msg = metaWrite(kind, hash, name, text)
        TriggerClientEvent('fullmec:saveResult', src, ok, tostring(msg))
        print(('[fullmec] %s gravou %s.meta do carro %s: %s'):format(
            GetPlayerName(src) or src, kind, tostring(name or hash), ok and 'ok' or ('FALHOU: ' .. tostring(msg))))
    end)
end)

-- ---------------------------------------------------------------- aba Acesso (gerência)

RegisterNetEvent('fullmec:accessAdd', function(input)
    local src = source
    if not canManage(src) then
        TriggerClientEvent('fullmec:access', src, {},
            ('Só a gerência (nível até %d) pode liberar acesso.'):format(MIN_MANAGE), 'bad')
        return
    end

    local entry, why = addPerm(input, GetPlayerName(src) or tostring(src))
    if not entry then
        TriggerClientEvent('fullmec:access', src, accessPayload(), why, 'bad')
        return
    end

    permCache = {}
    print(('[fullmec] %s liberou %s (%s)'):format(GetPlayerName(src) or src, entry.name, entry.key))
    TriggerClientEvent('fullmec:access', src, accessPayload(),
        ('%s agora pode usar o FULLMEC.'):format(entry.name), 'ok')
end)

RegisterNetEvent('fullmec:accessRemove', function(key)
    local src = source
    if not canManage(src) then
        TriggerClientEvent('fullmec:access', src, {},
            ('Só a gerência (nível até %d) pode mexer na lista de acesso.'):format(MIN_MANAGE), 'bad')
        return
    end
    if type(key) ~= 'string' then return end

    permCache = {}
    local entry = removePerm(key)
    if not entry then
        TriggerClientEvent('fullmec:access', src, accessPayload(), 'Essa pessoa não está mais na lista.', 'bad')
        return
    end

    -- só fecha o menu de quem perde o acesso de verdade: quem tem nível de staff continua dentro
    local online = onlineSourceOf(entry.ids)
    if online and not hasPerm(online) then
        TriggerClientEvent('fullmec:revoked', online)
    end

    print(('[fullmec] %s removeu o acesso de %s (%s)'):format(GetPlayerName(src) or src, entry.name, entry.key))
    TriggerClientEvent('fullmec:access', src, accessPayload(),
        ('%s não pode mais usar o FULLMEC.'):format(entry.name), 'ok')
end)

RegisterNetEvent('fullmec:save', function(hash, name, values, flags, sub, hint)
    local src = source
    if not hasPerm(src) then
        TriggerClientEvent('fullmec:saveResult', src, false, 'Sem permissão para salvar.')
        return
    end

    hash = cleanHash(hash)
    if not hash then
        TriggerClientEvent('fullmec:saveResult', src, false, 'Veículo inválido.')
        return
    end

    name = cleanName(name)
    values = sanitizeValues(values)
    flags = sanitizeFlags(flags)
    sub = isSubClass(sub) and sub or nil
    hint = type(hint) == 'string' and string.upper(hint:gsub('%s+', '')) or nil
    if hint == '' then hint = nil end

    if next(values) == nil then
        TriggerClientEvent('fullmec:saveResult', src, false, 'Nenhum valor válido recebido; nada foi salvo.')
        return
    end

    -- Autosave do FECHAR manda os mesmos números que a UI acabou de salvar: nada é reescrito
    -- (nem arquivo do carro, nem override, nem exports). Só responde que já estava assim.
    local antes = saves[hash]
    if antes then
        local mesmosValores = true
        local n = 0
        for id, v in pairs(values) do
            n = n + 1
            if tonumber(antes.values[id]) ~= tonumber(v) then mesmosValores = false end
        end
        if mesmosValores and n ~= 0 then
            local cont = 0
            for _ in pairs(antes.values) do cont = cont + 1 end
            if cont == n then
                local mesmasFlags = true
                for k, v in pairs(flags) do
                    if tostring(antes.flags and antes.flags[k] or '') ~= tostring(v) then mesmasFlags = false end
                end
                if mesmasFlags then
                    TriggerClientEvent('fullmec:syncOne', -1, hash, antes, modelsOfHandling((antes.handling or antes.name)))
                    TriggerClientEvent('fullmec:saveResult', src, true,
                        ('Handling de %s já estava com esses valores (nada reescrito).'):format(name))
                    return
                end
            end
        end
    end

    -- O nome que o jogo consulta é o handlingId do vehicles.meta, e não necessariamente o
    -- nome que aparece no painel. Sem isso o override do FULLMEC é escrito num nome que
    -- nenhum carro lê, e a handling volta ao de fábrica no restart.
    forgetHandlingNames(hash)
    local hn = handlingNameFor(hash, { name = name, handling = hint })

    local patched, why, whyKind, whyRes, sourceFlags
    if Config.PatchSourceHandling ~= false then
        patched, why, whyKind, whyRes, sourceFlags = saveHandlingAtSource(
            hn.name, values, flags, tuneSubClass({ sub = sub }, hn.name),
            saves[hash] and saves[hash].source and {
                resource = saves[hash].source.resource,
                path = saves[hash].source.path,
            })
    end

    local entry = {
        name   = name,
        -- nome efetivo da handling (o que vai no <handlingName> do override)
        handling = hn.name,
        values = values,
        -- Sem escrita no arquivo do carro, usa as flags originais que ele tinha (sourceFlags)
        -- em vez de trocar tudo pelo Config.DefaultFlags no override.
        flags  = (patched and patched.flags) or sourceFlags or flags,
        by     = GetPlayerName(src) or tostring(src),
        at     = os.date('%Y-%m-%d %H:%M'),
        source = patched and {
            resource = patched.resource,
            path = patched.path,
            backup = patched.backup,
        } or (saves[hash] and saves[hash].source) or nil,
        -- true = a linha vive no arquivo do carro; o override do FULLMEC não repete o nome
        persisted = patched and true or nil,
        -- bloco de SubHandlingData que este tune escreve (carro ou moto)
        sub    = tuneSubClass({ sub = sub or (patched and patched.sub) }, hn.name),
    }

    saves[hash] = entry
    persist()
    persistMeta()

    -- cópia solta para colar no handling.meta de um resource de carro
    local cls = tuneSubClass(entry, hn.name)
    SaveResourceFile(RES, 'exports/' .. hn.name .. '.xml',
        buildItem(hn.name, entry.values, entry.flags, nil, cls, subRef(cls, hn.name)) .. '\n', -1)

    local msg
    local reiniciar
    if patched then
        reiniciar = patched.resource
        msg = ('Handling salva para %s. A entrada original foi atualizada em %s/%s; o backup individual do carro está em %s.')
            :format(name, patched.resource, patched.path, patched.backup)
        if patched.zeroed and #patched.zeroed > 0 then
            msg = msg .. (' Atenção, %d campo(s) que o jogo não devolve na leitura foram gravados como 0: %s.'):format(
                #patched.zeroed, table.concat(patched.zeroed, '; '))
        end
    else
        local motivo
        if whyKind == 'blocked' then
            motivo = (' %s. O original está guardado em %s e o tune está valendo pelo data/handling.meta do FULLMEC. Para gravar dentro do carro, coloque no server.cfg: add_filesystem_permission %s write %s.'):format(
                why, BACKUP_DIR, RES, whyRes or '<resource do carro>')
        elseif whyKind == 'notfound' then
            motivo = ' O handling original desse carro fica dentro do RPF do jogo; o tune está valendo pelo data/handling.meta do FULLMEC.'
        elseif whyKind then
            motivo = (' O original não foi substituído (%s); o tune está valendo pelo data/handling.meta do FULLMEC.'):format(tostring(why))
        else
            motivo = ' Gerado no data/handling.meta do FULLMEC.'
        end
        msg = ('Handling salva para %s.%s Reinicie o FULLMEC para todos pegarem do spawn.'):format(name, motivo)
    end

    -- quando o nome do painel não é o nome que o jogo lê, isso tem que aparecer: é a única
    -- pista de por que a handling "não pegava" depois do restart.
    if hn.name ~= name then
        msg = ('%s No jogo, a handling deste carro se chama %s (%s): foi esse nome que o arquivo usou.'):format(msg, hn.name, hn.why)
    end

    -- o jogo só lê o HANDLING_FILE no start do resource DONO do arquivo: sem isso, "salvei e
    -- continuou igual" não tem resposta. Daqui a pouco a checagem automática pergunta ao jogo
    -- o que ele montou e só te avisa se não bater.
    if reiniciar then
        msg = msg .. (' O jogo relê esse arquivo no start do %s: rode "restart %s" (sem carro desse modelo vivo '
            .. 'por perto) para valer no spawn de todos. O FULLMEC confere sozinho em alguns segundos.')
            :format(reiniciar, reiniciar)
    else
        msg = msg .. ' O jogo relê o arquivo no start do FULLMEC: rode restart FULLMEC para valer no spawn de '
            .. 'todos. O FULLMEC confere sozinho em alguns segundos.'
    end

    TriggerClientEvent('fullmec:syncOne', -1, hash, entry, modelsOfHandling(hn.name))
    TriggerClientEvent('fullmec:saveResult', src, true, msg)

    print(('[fullmec] %s salvou o handling de %s (%s) handling=%s'):format(entry.by, name, hash, hn.name))
    if patched then
        print(('[fullmec] original de %s substituído em %s/%s | backup: %s'):format(
            name, patched.resource, patched.path, patched.backup))
    elseif why then
        print(('[fullmec] original de %s não substituído: %s'):format(name, why))
    end

    -- o salvamento acabou de reescrever o arquivo: daqui a pouco o FULLMEC pergunta ao jogo
    -- o que ele montou e só fala com o admin se não bateu
    mountLater(src)
end)

RegisterNetEvent('fullmec:delete', function(hash)
    local src = source
    if not hasPerm(src) then
        TriggerClientEvent('fullmec:saveResult', src, false, 'Sem permissão.')
        return
    end

    hash = cleanHash(hash)
    local entry = hash and saves[hash]
    if not entry then
        TriggerClientEvent('fullmec:saveResult', src, false, 'Não existe tune salvo para este carro.')
        return
    end

    local restored = false
    if entry.source then
        restored = restoreSource(entry)
    end

    saves[hash] = nil
    forgetHandlingNames(hash)
    persist()
    persistMeta()
    TriggerClientEvent('fullmec:syncOne', -1, hash, false)

    local msg = 'Tune de ' .. entry.name .. ' apagado.'
    if entry.source then
        msg = msg .. (restored
            and (' Original restaurado em ' .. entry.source.resource .. '/' .. entry.source.path .. '.')
            or (' Não consegui restaurar o original em ' .. entry.source.resource .. '/' .. entry.source.path .. ' (backup em ' .. BACKUP_DIR .. ').'))
    end
    TriggerClientEvent('fullmec:saveResult', src, true, msg)

    print(('[fullmec] %s apagou o tune salvo de %s (%s)'):format(GetPlayerName(src) or src, entry.name, hash))
    if entry.source then
        print(('[fullmec] original de %s %s'):format(entry.name, restored and 'restaurado do backup' or 'NÃO restaurado (backup preservado)'))
    end
end)

-- Console: refaz o índice depois de adicionar/trocar um resource de carro sem reiniciar o FULLMEC.
RegisterCommand('fullmec_reindex', function(src)
    if src ~= 0 then return end
    print('[fullmec] refazendo o índice de handling e o de veículos dos resources...')
    CreateThread(function()
        buildIndex()
        buildVehicleIndex()
        for _, l in ipairs(conflictReport()) do print('[fullmec] ' .. l) end
    end)
end, true)

-- Console ou dono no jogo: mostra qual NOME DE HANDLING o FULLMEC está usando para cada tune.
-- É a resposta para "salvei e depois do restart voltou ao normal": se o nome escrito no arquivo
-- não é o handlingId que o vehicles.meta do carro aponta, nenhum carro lê aquele override.
RegisterCommand('fullmec_names', function(src)
    local fromConsole = tonumber(src) == 0
    if not fromConsole and not canManage(src) then return end
    if not sourceIndex then buildIndex() end

    local list = {}
    for hash, e in pairs(saves) do list[#list + 1] = { hash = hash, e = e } end
    if #list == 0 then
        print('[fullmec] nenhum tune salvo neste servidor.')
        return
    end
    table.sort(list, function(a, b) return tostring(a.e.name) < tostring(b.e.name) end)

    local aviso = 0
    for _, it in ipairs(list) do
        local hn = handlingNameFor(it.hash, it.e)
        local sub = subClassOf(it.e)
        local extra = ''
        if hn.name ~= it.e.name then
            aviso = aviso + 1
            extra = '   <-- o jogo lê pelo nome acima, não pelo nome do painel'
        end
        print(('[fullmec] %-12s handling=%-12s %-18s hash=%s (%s)%s')
            :format(it.e.name or '?', hn.name or '?', sub == 'CBikeHandlingData' and 'MOTO' or 'carro',
                tostring(it.hash), hn.why, extra))
    end
    print(('[fullmec] %d tune(s), %d com nome de painel diferente do nome que o jogo lê.'):format(#list, aviso))
    if fromConsole then
        TriggerClientEvent('fullmec:notify', -1,
            ('~g~FULLMEC:~s~ nomes de handling conferidos no console (%d tunes, %d corrigidos).'):format(#list, aviso))
    end
end, true)

-- Console: libera alguém mesmo se você ficou sem o ID de dono (nunca tranca o dono fora).
-- Aceita ID online, license:..., steam:..., discord:..., fivem:... ou SteamID64 puro.
RegisterCommand('fullmec_allow', function(src, args)
    if src ~= 0 then return end
    local entry, why = addPerm(table.concat(args, ''), 'console')
    if entry then
        print(('[fullmec] %s liberado (%s).'):format(entry.name, entry.key))
    else
        print(('[fullmec] não deu para liberar: %s'):format(why or '?'))
    end
end, true)

-- Console: força o servidor a usar as handlings editadas agora (reescreve os arquivos e
-- manda todos os jogadores reaplicarem nos carros que já estão no mapa).
RegisterCommand('fullmec_force', function(src)
    if tonumber(src) ~= 0 then return end
    CreateThread(function()
        if not sourceIndex then buildIndex() end
        print('[fullmec] ' .. forcePass('console'))
        TriggerClientEvent('fullmec:forceRecreate', -1)
        mountLater(nil)
    end)
end, true)

-- ---------------------------------------------------------------- o que o JOGO montou
-- Cada client compara o handling que o jogo deu ao carro NO SPAWN (antes de qualquer apply
-- do script) com o tune salvo, e devolve o veredito. É a resposta para "salvei e não mudou
-- nada": o data/handling.meta é lido pelo jogo no start do FULLMEC, então tune salvo depois
-- disso está no arquivo, mas ainda não está no jogo.
local MOUNT_REPORT = {}
local MOUNT_GERACAO = 0
local RECREATED = {}

RegisterNetEvent('fullmec:mountedReport', function(hash, name, ok, dif)
    local src = source
    if type(hash) ~= 'string' or ok == nil then return end
    MOUNT_REPORT[hash] = {
        name = tostring(name or '?'),
        ok = ok == true,
        dif = type(dif) == 'table' and dif or {},
        who = GetPlayerName(src) or '?',
    }
end)

-- Cada client avisa quando recriou um carro para o jogo montar o câmbio com o tune. É o
-- histórico da rodada: sem isso, "forcou?" viraria adivinhação.
RegisterNetEvent('fullmec:recreated', function(hash, name, why)
    local src = source
    if type(hash) ~= 'string' then return end
    RECREATED[#RECREATED + 1] = { name = tostring(name or '?'), why = tostring(why or '?') }
    print(('[fullmec] %s recriou %s (%s): o jogo montou o câmbio com o tune'):format(
        GetPlayerName(src) or '?', tostring(name), tostring(why)))
end)

local function mountLines()
    local lines, ruins, semCarro = {}, 0, 0
    for hash, e in pairs(saves) do
        local r = MOUNT_REPORT[hash]
        if not r then
            semCarro = semCarro + 1
            lines[#lines + 1] = ('%s: nenhum carro deste modelo no mapa para conferir'):format(e.name or hash)
        elseif r.ok then
            lines[#lines + 1] = ('%s: o jogo montou a handling editada'):format(e.name or hash)
        else
            ruins = ruins + 1
            lines[#lines + 1] = ('%s: NASCEU COM OUTRA HANDLING -> %s'):format(
                e.name or hash, table.concat(r.dif, '; '))
        end
    end
    table.sort(lines)
    return lines, ruins, semCarro
end

-- Pergunta aos clients, espera a resposta e devolve o resumo. Roda dentro de CreateThread.
-- silencioso = true é a checagem automática depois de salvar: só abre a boca quando tem
-- problema (aviso todo santo dia é barulho, não informação).
-- O RECREATED da rodada é limpo por quem agenda (mountLater / fullmec_verificar), ANTES do
-- atraso: senão os carros que o próprio Forçar recriou chegariam antes da limpeza e sumiriam
-- do relatório da rodada que eles causaram.
local function mountAsk(para, silencioso)
    MOUNT_REPORT = {}
    TriggerClientEvent('fullmec:verify', -1)
    Wait(math.max(1200, tonumber(Config.AutoVerifyWaitMs) or 3000))

    local lines, ruins, semCarro = mountLines()

    print('[fullmec] o que o JOGO montou para cada tune salvo:')
    if #lines == 0 then print('    nenhum tune salvo') end
    for _, l in ipairs(lines) do print('    ' .. l) end
    if #RECREATED > 0 then
        print(('[fullmec] %d carro(s) recriado(s) pelos clients nesta rodada: %s')
            :format(#RECREATED, table.concat((function()
                local nomes = {}
                for _, r in ipairs(RECREATED) do nomes[#nomes + 1] = r.name end
                return nomes
            end)(), ', ')))
    end

    -- Qual restart falta? O aviso genérico "restart FULLMEC" está errado para o tune que foi
    -- gravado no arquivo do próprio carro: esse nome não está mais no override do FULLMEC, e o
    -- jogo relê o arquivo no start do RESOURCE DO CARRO.
    local paraRestart = {}
    for hash, e in pairs(saves) do
        local r = MOUNT_REPORT[hash]
        if r and not r.ok and isPersisted(e) and e.source then paraRestart[e.source.resource] = true end
    end
    local restarts = {}
    for res in pairs(paraRestart) do restarts[#restarts + 1] = res end
    table.sort(restarts)

    local aviso
    if ruins > 0 then
        aviso = ('%d tune(s) com carro nascendo SEM a handling editada.%s O jogo lê a handling no start do '
            .. 'resource: rode "restart FULLMEC" (sem carro tunado vivo por perto) para o que está no '
            .. 'override, e nos carros em que alguém dirige o FULLMEC recria sozinho.')
            :format(ruins, #RECREATED > 0 and (' %d já foi recriado.' ):format(#RECREATED) or '')
        if #restarts > 0 then
            local comandos = {}
            for _, res in ipairs(restarts) do comandos[#comandos + 1] = 'restart ' .. res end
            aviso = aviso .. (' Os tunes gravados no arquivo do carro (%s) só entram no jogo com: %s.')
                :format(table.concat(restarts, ', '), table.concat(comandos, ' + '))
        end
    elseif semCarro > 0 then
        aviso = ('%d tune(s) sem carro no mapa para conferir.'):format(semCarro)
    else
        aviso = 'o jogo montou a handling editada em todo carro tunado que apareceu.'
    end
    print('[fullmec] ' .. aviso)

    if not para then return ruins, aviso end

    if (not silencioso) or ruins > 0 then
        TriggerClientEvent('fullmec:notify', para, '~m~FULLMEC:~s~ ' .. aviso)
        if not silencioso then
            for i = 1, math.min(#lines, 10) do
                TriggerClientEvent('fullmec:notify', para, '~m~FULLMEC:~s~ ' .. lines[i])
            end
        end
    end
    return ruins, aviso
end

-- Checagem automática depois de salvar/forçar: remarcada a cada salvamento novo, para não
-- acumular verificação em cima de verificação.
mountLater = function(src)
    if Config.AutoVerify == false then return end
    MOUNT_GERACAO = MOUNT_GERACAO + 1
    local minha = MOUNT_GERACAO
    RECREATED = {}
    CreateThread(function()
        Wait(math.max(1500, tonumber(Config.AutoVerifyDelayMs) or 4000))
        if minha ~= MOUNT_GERACAO then return end
        mountAsk(src, true)
    end)
end

RegisterCommand('fullmec_verificar', function(src)
    local fromConsole = tonumber(src) == 0
    if not fromConsole and not canManage(src) then return end

    RECREATED = {}
    CreateThread(function()
        -- console (src 0) não é jogador: quem roda pelo console lê o print. O atalho
        -- `fromConsole and nil or src` NÃO faz isso (nil or src devolve src), então o aviso
        -- saía para o "player 0".
        local alvo
        if not fromConsole then alvo = src end
        mountAsk(alvo, false)
    end)
end, true)

-- GRVA cada tune no handling.meta que veio junto com o carro e tira a cópia do override do
-- FULLMEC, para o jogo montar UMA entrada por nome. Snapshot do override antes, backups na
-- pasta BACKUPS. É o "persistir" que ele pediu: a edição fica com o carro, não com o script.
RegisterCommand('fullmec_persistir', function(src)
    local fromConsole = tonumber(src) == 0
    if not fromConsole and not canManage(src) then return end
    local para
    if not fromConsole then para = src end

    CreateThread(function()
        if not sourceIndex then buildIndex() end
        local antes = snapshotOverride(true)
        local msg = forcePass('persistir')
        print('[fullmec] ' .. msg)
        print(('[fullmec] override de antes guardado em %s'):format(antes or (BACKUP_DIR .. ' (já havia snapshot igual)')))
        print('[fullmec] o arquivo do carro só entra no jogo no start do resource dele: rode restart <resource do carro>.')
        if para then TriggerClientEvent('fullmec:notify', para, '~m~FULLMEC:~s~ ' .. msg) end
        -- Depois de mover a linha para o arquivo do carro vale perguntar ao jogo o que ele
        -- montou: se o resource do carro não foi reiniciado, é aqui que aparece.
        mountLater(para)
    end)
end, true)

-- Onde cada handling existe neste servidor. É a prova das duplicatas: um mesmo
-- <handlingName> montado por dois resources iniciados (ou o tune no override do FULLMEC e o
-- arquivo do carro parados lado a lado) e nada aqui é decidido por ordem de sorteio.
RegisterCommand('fullmec_duplicatas', function(src)
    local fromConsole = tonumber(src) == 0
    if not fromConsole and not canManage(src) then return end

    if not sourceIndex then buildIndex() end

    local lines = {}
    for model, lista in pairs(sourceDups or {}) do
        local onde = {}
        for _, hit in ipairs(lista) do onde[#onde + 1] = ('%s/%s'):format(hit.resource, hit.path) end
        table.sort(onde)
        lines[#lines + 1] = ('%s: %d resources iniciados montam esse nome -> %s'):format(model, #lista, table.concat(onde, ' | '))
    end

    local sobra = 0
    for hash, e in pairs(saves) do
        local hn = handlingNameFor(hash, e)
        local hit = sourceIndex and sourceIndex[hn.name]
        if hit and not isPersisted(e) then
            sobra = sobra + 1
            lines[#lines + 1] = ('%s: o tune está no override do FULLMEC E existe arquivo do carro em %s/%s -> fullmec_persistir grava nele e tira daqui')
                :format(hn.name, hit.resource, hit.path)
        end
    end

    -- o relatório do boot, na hora: letra morta, handlingId sem entrada, duplicata e modelo
    -- em dois resources. É o que responde "salvei e não pegou" sem ligar o servidor.
    for _, l in ipairs(conflictReport()) do lines[#lines + 1] = l end

    table.sort(lines)

    print('[fullmec] duplicatas de handling neste servidor:')
    if #lines == 0 then
        print('    nenhuma: cada handling montada existe em um lugar só')
    else
        for _, l in ipairs(lines) do print('    ' .. l) end
    end
    print(('[fullmec] %d tune(s) no override, %d com arquivo do próprio carro'):format(
        countKeys(saves), (function()
            local n = 0
            for _, e in pairs(saves) do if isPersisted(e) then n = n + 1 end end
            return n
        end)()))

    if not fromConsole then
        TriggerClientEvent('fullmec:notify', src,
            ('~m~FULLMEC:~s~ %d linha(s) de duplicata: veja o console do servidor.'):format(#lines))
    end
end, true)

-- Console ou dono no jogo: mostra o nível REAL de cada jogador online e o que o FULLMEC
-- aceitou para ele. É a resposta para "não sei qual é o meu nível de admin".
RegisterCommand('fullmec_levels', function(src)
    local fromConsole = tonumber(src) == 0
    if not fromConsole and not canManage(src) then return end

    local lines = {}
    for _, raw in ipairs(GetPlayers()) do
        local n = math.floor(tonumber(raw) or -1)
        if n >= 0 then
            permCache[n] = nil
            local lv = playerLevels(n) or {}
            local ace = aceRank(n)
            local ok, via, rank = checkPerm(n)
            lines[#lines + 1] = ('ID %d %s | nível %s (%s) | QBCore: %s | ACE: %s | FULLMEC: %s'):format(
                n, GetPlayerName(n) or '?',
                tostring(rank or 'nenhum'), labelOf(rank),
                #lv > 0 and table.concat(lv, ',') or '(nenhum)',
                ace or '(nenhum)',
                ok and ('LIBERADO por ' .. tostring(via)) or 'BLOQUEADO')
        end
    end

    if #lines == 0 then lines[1] = 'nenhum jogador online' end
    table.sort(lines)

    print('[fullmec] níveis de admin dos jogadores online:')
    for _, l in ipairs(lines) do print('    ' .. l) end

    if not fromConsole then
        for i = 1, math.min(#lines, 12) do
            TriggerClientEvent('fullmec:notify', src, '~m~FULLMEC:~s~ ' .. lines[i])
        end
    end
end, false)

-- O jogador saiu: a decisão cacheada dele não vale para o próximo que pegar o ID.
AddEventHandler('playerDropped', function()
    local n = math.floor(tonumber(source) or -1)
    if n >= 0 then permCache[n] = nil end
end)

registerLevels()
loadSaves()
loadPerms()
migrateBackups()

-- O saves.json pode ter sumido (pasta restaurada, queda no meio do gravar). Antes de
-- qualquer coisa, recupera os tunes que ainda estão escritos no data/handling.meta.
local imported = importFromMeta()

print(('[fullmec] v%s | donos (IDs): %s | liberados: %d | tunes salvos: %d%s'):format(
    tostring(Config.Version), table.concat(Config.OwnerIds or {}, ', '),
    #perms.users, countKeys(saves),
    imported > 0 and (' (%d recuperado(s) do data/handling.meta)'):format(imported) or ''))
print(('[fullmec] escada de níveis: %s | entra até %d, gerencia até %d | ACE: %s | use fullmec_levels para ver o nível de quem está online')
    :format(escadaText(), MIN_USE, MIN_MANAGE, table.concat(Config.AcePermissions or {}, ', ')))
print('[fullmec] nomes de handling conferidos: use fullmec_names no console (o jogo lê pelo handlingId do vehicles.meta, que pode ser diferente do nome do painel).')
print(('[fullmec] onde cada handling mora: fullmec_duplicatas mostra o que está no arquivo do carro e o que está no override do FULLMEC; fullmec_persistir grava tudo no arquivo do carro (cópia com data em %s) e tira a duplicata do override.'):format(BACKUP_DIR))
print('[fullmec] o jogo leu data/handling.meta AGORA (nesta linha do log dele aparece "Loading N handling entries from resources:/FULLMEC/data/handling.meta"). Tune salvo depois disto já está no arquivo, mas ainda NÃO no jogo: use fullmec_verificar e, para valer no spawn de todos, restart FULLMEC (ou o restart do resource do carro, se a handling foi gravada nele).')

-- No boot só regenera se existe tune salvo: saves.json vazio/ilegível não pode apagar
-- entradas que foram colocadas à mão no data/handling.meta.
if next(saves) ~= nil then persistMeta() end

-- Start do servidor / restart do FULLMEC: refaz a persistência das handlings editadas, apaga
-- as duplicatas e MANDA PARA TODOS os clients reativar, sem ninguém abrir o menu. É a
-- resposta para "dei restart e a handling voltou ao normal" e para o "abrir e fechar o menu
-- para forçar" que se fazia na mão: o que faz valer é a passada, não o menu.
if Config.ForceAtBoot ~= false and Config.ForceHandling ~= false and next(saves) ~= nil then
    CreateThread(function()
        -- Os índices dos resources são montados ~1,5-2,5 s depois do start. Sem esperar por
        -- eles, a passada não acharia o arquivo de nenhum carro addon e diria que nada foi
        -- reescrito -- e o relatório de conflito não teria o que dizer.
        local tries = 0
        while (not sourceIndex or not VEH) and tries < 300 do
            Wait(100)
            tries = tries + 1
        end

        print('[fullmec] ' .. forcePass('start do servidor'))

        local linhas = conflictReport()
        if #linhas > 0 then
            print(('[fullmec] %d conflito(s) de handling neste servidor:'):format(#linhas))
            for _, l in ipairs(linhas) do print('    ' .. l) end
        else
            print('[fullmec] nenhum conflito de handling: cada carro tem uma entrada só, com os números salvos.')
        end

        -- O arquivo já está certo no disco; isto aqui é o "aplica agora em todos os carros de
        -- todos os jogadores", sem esperar o próximo spawn nem o próximo restart.
        if Config.BootForceAll ~= false then
            TriggerClientEvent('fullmec:bootForce', -1)
        end
    end)
end
