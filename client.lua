-- FULLMEC - client
-- Lê e aplica o handling do veículo em que você está usando as natives de handling.
-- Toda mudança passa por clamp (travas do config.lua) antes de chegar no jogo.

local FieldById = {}
for _, f in ipairs(Config.Fields) do FieldById[f.id] = f end

local isOpen = false
local keepInput = false          -- "modo dirigir": mouse no menu + teclado no jogo
local rebuilding = false         -- evita o vigia fechar o menu no meio de uma recriação
local currentVeh = 0
local originals = {}             -- [veículo] = valores originais (antes de qualquer mudança)
local appliedVeh = {}            -- [veículo] = true se o tune salvo já foi aplicado
local tuneValues = {}            -- [veículo] = o que está valendo agora (para reafirmar se outro script resetar)
local saved = {}                 -- [hash do modelo] = tune salvo (vem do servidor)
local byHandling = {}            -- [HANDLING] = { hash, ... } todo carro cujo vehicles.meta pede esta handling
local savedX = {}                -- [hash] = o tune que VALE para este modelo (o dele ou o da handling dele)
local spawnInfo = nil            -- ficha do carro aberto no menu: { hash, model, handling, res } (vem do servidor)
local builtWith = {}             -- [veículo] = valores com que o jogo montou este carro (depois de recriar)
local recreateTries = {}         -- [veículo] = quantas vezes o FULLMEC já refez este carro (cadeia)
local MAX_RECREATE = 3           -- teto da cadeia: recriar em loop é pior que atrasar uma troca
local uiState = {}               -- [veículo] = { values = {...}, dirty = bool } — o que a sua tela deixou no carro
local autoRebuildToken = 0       -- juntador de arrastos seguidos: uma recriação por rajada, não uma por clique

-- ---------------------------------------------------------------- utilidades

local function notify(msg)
    BeginTextCommandThefeedPost('STRING')
    AddTextComponentSubstringPlayerName(msg)
    EndTextCommandThefeedPostTicker(false, false)
end

local function clamp(n, lo, hi)
    if n < lo then return lo end
    if n > hi then return hi end
    return n
end

local function round6(n)
    return math.floor(n * 1000000 + 0.5) / 1000000
end

local function isFinite(n)
    return type(n) == 'number' and n == n and n ~= math.huge and n ~= -math.huge
end

local function hashKey(veh)
    return string.format('%d', GetEntityModel(veh))
end

local function rebuildSavedIndex()
    savedX = {}
    local winners = {}
    for hash, e in pairs(saved) do
        local name = e.handling or hash
        local prev = winners[name]
        local rank = ('%016d|%s|%s|%s'):format(tonumber(e.revision) or 0, e.at or '',
            e.by == 'data/handling.meta' and '0' or '1', hash)
        if not prev or rank > prev.rank then winners[name] = { entry = e, rank = rank } end
    end
    for hash, e in pairs(saved) do
        local entry = winners[e.handling or hash].entry
        local models = byHandling[e.handling]
        if Config.ApplyToAllCars ~= false and type(models) == 'table' then
            for _, model in ipairs(models) do savedX[tostring(model)] = entry end
        end
    end
    for hash, e in pairs(saved) do savedX[hash] = winners[e.handling or hash].entry end
end

local function tuneOf(hash)
    return savedX[hash] or saved[hash]
end

local spawnNames = {}
local function vehicleName(veh)
    local hash = hashKey(veh)
    if spawnInfo and spawnInfo.hash == hash and type(spawnInfo.model) == 'string' then
        return spawnInfo.model
    end
    if spawnNames[hash] then return spawnNames[hash] end
    if type(GetAllVehicleModels) == 'function' then
        for _, model in ipairs(GetAllVehicleModels()) do
            local h = GetHashKey(model) % 4294967296
            if h >= 2147483648 then h = h - 4294967296 end
            spawnNames[string.format('%d', h)] = model
        end
        if spawnNames[hash] then return spawnNames[hash] end
    end
    local s = saved[hash]
    local candidates = { s and s.name or '', GetDisplayNameFromVehicleModel(GetEntityModel(veh)) or '' }
    for _, name in ipairs(candidates) do
        if name ~= '' and type(GetHashKey) == 'function' then
            local h = GetHashKey(name) % 4294967296
            if h >= 2147483648 then h = h - 4294967296 end
            if string.format('%d', h) == hash then return name end
        end
    end
    return 'MODELO ' .. hash
end

local function isValidVehicle(veh)
    return veh and veh ~= 0 and DoesEntityExist(veh) and IsEntityAVehicle(veh)
end

-- Native opcional: nem toda versão do client tem SetEntityMass.
-- Quando falta, o script simplesmente não tenta chamar (chamar mataria o apply inteiro).
local MassSetter
if SetEntityMass then
    MassSetter = function(veh, mass)
        SetEntityMass(veh, mass, true)
    end
end

-- Campos que o jogo SÓ monta no nascimento do veículo: mudaram, o FULLMEC recria o carro
-- sozinho (você continua dentro, com placa, tuning do LSCustoms, cor, vida e combustível).
-- Peso só entra aqui quando o client não tem a native de massa; com ela, o peso já muda ao vivo.
local REBUILD_WATCH
if MassSetter then
    REBUILD_WATCH = { nInitialDriveGears = true }
else
    REBUILD_WATCH = { nInitialDriveGears = true, fMass = true }
end

print(('[fullmec] client v%s | ajuste direto de massa: %s')
    :format(tostring(Config.Version), MassSetter and 'SIM' or 'NAO (use Recriar carro)'))

-- ---------------------------------------------------------------- ler / aplicar handling

local function readField(veh, f)
    if f.kind == 'int' then
        return GetVehicleHandlingInt(veh, 'CHandlingData', f.key)
    elseif f.kind == 'vec' then
        local v = GetVehicleHandlingVector(veh, 'CHandlingData', f.key)
        if f.axis == 'x' then
            return v.x
        elseif f.axis == 'y' then
            return v.y
        else
            return v.z
        end
    end
    return GetVehicleHandlingFloat(veh, 'CHandlingData', f.key)
end

-- CCarHandlingData (carro) e CBikeHandlingData (moto) ficam no <SubHandlingData> e não têm
-- native nenhuma: as natives de handling só aceitam "CHandlingData". Então o valor desses
-- campos vem do tune salvo/editado e, sem tune, da referência do modelo ou do padrão do config.
local function isMetaField(f) return f.cls ~= 'CHandlingData' end

local function callNative(fn, ...)
    if type(fn) ~= 'function' then return nil end
    local ok, a = pcall(fn, ...)
    if not ok then return nil end
    return a
end

-- Moto ou carro? É o bloco CBikeHandlingData (o empino, a inclinação) que decide, e o FULLMEC
-- testa mais de um sinal: chamar uma native que falta naquela build mataria a detecção inteira
-- se fosse por uma só. No enum do GTA V 8 = motocicleta e 13 = bicicleta — 19 é MILITAR, não
-- bicicleta (errar aqui escreve bloco de moto no tanque).
local BIKE_CLASS = { [8] = true, [13] = true }

local function isBike(veh)
    local model = GetEntityModel(veh)
    if callNative(IsThisModelABike, model) == true then return true, 'IsThisModelABike' end
    if callNative(IsThisModelAQuadbike, model) == true then return true, 'IsThisModelAQuadbike' end
    local cls = callNative(GetVehicleClass, veh)
    if cls ~= nil and BIKE_CLASS[math.floor(tonumber(cls) or -1)] then
        return true, 'classe ' .. tostring(cls)
    end
    return false
end

-- Qual bloco este veículo escreve: só moto usa CBikeHandlingData (é ali que mora o empino).
local function subClassOf(veh)
    if not isValidVehicle(veh) then return 'CCarHandlingData' end
    local bike = isBike(veh)
    return bike and 'CBikeHandlingData' or 'CCarHandlingData'
end

-- Hash no mesmo formato do hashKey(veh) (inteiro de 32 bits COM sinal).
local function hashOf(name)
    local h = callNative(GetHashKey, name)
    if h == nil then return nil end
    local n = math.floor(tonumber(h) or 0)
    if n >= 4294967296 then n = n % 4294967296 end
    if n >= 2147483648 then n = n - 4294967296 end
    return string.format('%d', n)
end

-- Nome efetivo da handling deste veículo: o que o jogo lê no <handlingId> do vehicles.meta.
-- No Sanchez o painel mostra SANCHEZ01 e a handling se chama SANCHEZ — um override escrito
-- com o nome do painel não é lido por carro nenhum, e é isso que faz a handling editada
-- "voltar ao normal" depois de reiniciar. Candidato só vale com o hash batendo.
local function handlingNameOf(veh)
    local reported = string.upper(tostring(vehicleName(veh)):gsub('%s+', ''))
    local hash = hashKey(veh)

    local map = type(Config.HandlingNames) == 'table' and Config.HandlingNames or nil
    local manual = map and (map[hash] or map[reported])
    if type(manual) == 'string' and manual:gsub('%s+', '') ~= '' then
        return string.upper(manual:gsub('%s+', '')), 'Config.HandlingNames'
    end

    -- O servidor já leu o <handlingId> deste carro no vehicles.meta (ficha que vem no abrir)
    -- ou deste tune (payload do salvar). É o nome que o jogo procura, sem regra de nome.
    if spawnInfo and spawnInfo.hash == hash and type(spawnInfo.handling) == 'string'
        and spawnInfo.handling ~= '' then
        return spawnInfo.handling, '<handlingId> do vehicles.meta (lido no servidor)'
    end
    local comTune = savedX[hash]
    if comTune and type(comTune.handling) == 'string' and comTune.handling ~= '' then
        return comTune.handling, 'handling deste tune, resolvida no servidor'
    end

    local seen = {}
    for _, c in ipairs({ reported, (reported:gsub('0+$', '')), (reported:gsub('%d+$', '')) }) do
        if c ~= '' and not seen[c] then
            seen[c] = true
            if hashOf(c) == hash then
                if c == reported then return c, 'nome do modelo' end
                return c, 'nome do modelo confirmado pelo hash'
            end
        end
    end
    return reported, 'nome que o painel mostra'
end

-- Números de fábrica daquele bloco: para moto, a referência real do modelo (Config.BikeRefs).
-- Sem isso, um campo que ninguém tocou iria para 0 no override e a moto perderia a inclinação.
local function subRef(cls, name)
    if cls ~= 'CBikeHandlingData' then return nil end
    local refs = Config.BikeRefs
    if type(refs) ~= 'table' or type(name) ~= 'string' then return nil end
    local r = refs[name]
    return type(r) == 'table' and r or nil
end

-- As faixas de DICA do painel: onde os números dos carros REAIS desta classe ficam, medidas em
-- hints.lua. Não trava nada e não pode ser arrastada — é fundo translúcido dentro da barra, com
-- o veredito escrito na explicação. Classe sem dados = nenhuma faixa aparece.
local function hintsFor(veh)
    local byClass = type(Config.RealHints) == 'table' and Config.RealHints or nil
    if not byClass then return nil end

    local cls = callNative(GetVehicleClass, veh)
    if cls == nil then return nil end
    cls = math.floor(tonumber(cls) or -1)
    local bag = byClass[cls]
    if type(bag) ~= 'table' then return nil end

    local fields, usados = {}, 0
    for _, f in ipairs(Config.Fields) do
        local b = bag[f.key]
        if type(b) == 'table' and b[1] and b[2] and b[3] and b[4] and b[5] then
            fields[f.id] = { lo = b[1], t25 = b[2], med = b[3], t75 = b[4], hi = b[5], cars = tonumber(b[6]) or 0 }
            usados = usados + 1
        end
    end
    if usados == 0 then return nil end

    local names = type(Config.ClassNames) == 'table' and Config.ClassNames or nil
    local level = math.floor(tonumber(Config.RealHintBands) or 2)
    return {
        class = cls,
        label = names and names[cls] or nil,
        bands = math.min(2, math.max(1, level)),
        campos = usados,
        fields = fields,
    }
end

-- Tunagem LSCustoms instalada NO CARRO AGORA (o padrão de tunagem do GTA V). Os slots de
-- desempenho do jogo: 11 = motor, 12 = freios, 13 = câmbio, 15 = suspensão e 16 = blindagem
-- (GetVehicleMod volta -1 quando o slot está de fábrica, 0..tot-1 quando instalou) e o
-- 18 é o turbo (toggle). Modelos sem slots de tuning (barco, avião, heli) devolvem
-- available=false: não adianta falar de "full tuning" para o que o LSCustoms não alcança.
-- Isso é só LEITURA: nada aqui instala ou mexe em mod do carro.
local TUNE_SLOTS = {
    { id = 'motor', slot = 11 },
    { id = 'freios', slot = 12 },
    { id = 'cambio', slot = 13 },
    { id = 'susp', slot = 15 },
    { id = 'blind', slot = 16 },
}

local function readTune(veh)
    local parts, soma, cnt, anySlot, full = {}, 0, 0, false, true
    for _, s in ipairs(TUNE_SLOTS) do
        local tot = math.floor(tonumber(callNative(GetNumVehicleMods, veh, s.slot)) or 0)
        if tot > 0 then
            local lvl = math.floor(tonumber(callNative(GetVehicleMod, veh, s.slot)) or -1)
            if lvl < -1 or lvl > tot - 1 then lvl = -1 end
            local frac = (lvl + 1) / tot
            parts[s.id] = { lvl = lvl, max = tot - 1 }
            soma = soma + frac
            cnt = cnt + 1
            anySlot = anySlot or lvl >= 0
            if frac < 0.999 then full = false end
        end
    end
    if cnt == 0 then return { available = false } end

    local turbo = callNative(IsToggleModOn, veh, 18) == true
    soma = soma + (turbo and 1 or 0)
    cnt = cnt + 1
    if not turbo then full = false end

    local pct = math.floor((soma / cnt) * 100 + 0.5)
    return { available = true, pct = pct, full = pct >= 100, turbo = turbo, parts = parts }
end

-- O quanto o tuning instalado desloca o alvo realista: o padrão do GTA V é o motor dar
-- ~+8% de força por nível (L1→L4 soma ~24%) e o turbo mais ~9%; o freio dá ~+8% por nível
-- (L1=L2=L3 soma ~16%). É o mesmo raciocínio que o jogo usa por baixo dos panos, mantido
-- no config para quem quiser calibrar.
local TUNE_MOTOR_POR_NIVEL = 0.08
local TUNE_TURBO = 0.09
local TUNE_FREIO_POR_NIVEL = 0.08

local function tuneFactors(veh)
    local t = readTune(veh)
    local fm, fb, text = 1.0, 1.0, nil
    if t and t.available then
        local pm, pf = t.parts and t.parts.motor, t.parts and t.parts.freios
        if pm then fm = fm + TUNE_MOTOR_POR_NIVEL * ((pm.lvl + 1) / (pm.max + 1)) end
        if t.turbo then fm = fm + TUNE_TURBO end
        if pf then fb = fb + TUNE_FREIO_POR_NIVEL * ((pf.lvl + 1) / (pf.max + 1)) end
        text = t.full and 'FULL TUNING' or ('tunado %d%%'):format(t.pct)
    end
    return t, fm, fb, text
end

-- A segunda faixa do painel: o QUE O CARRO REAL PARECIDO diz (realistic.lua, pesquisado por
-- "realistic handling <nome>" + ficha do fabricante), com a margem do config para os dois
-- lados. Dica pura: nada aqui escreve no carro, no tune ou no arquivo.
-- Campo que a ficha não entrega cai na MEDIANA da classe (hints.lua) - e cada campo volta com
-- um "de" dizendo de onde saiu, porque dica sem origem não é dica, é chute.
local function realisticKey(veh)
    local t = type(Config.Realistic) == 'table' and Config.Realistic or nil
    if not t then return nil end

    local al = type(Config.RealisticAlias) == 'table' and Config.RealisticAlias or {}
    local nomes = { vehicleName(veh) }
    local s = tuneOf(hashKey(veh))
    if s then nomes[#nomes + 1] = s.handling; nomes[#nomes + 1] = s.name end

    for _, n in ipairs(nomes) do
        local up = tostring(n or ''):upper():gsub('%s+', '')
        if up ~= '' then
            if t[up] then return up end
            if al[up] and t[al[up]] then return al[up] end
        end
    end
    return nil
end

local function realisticFor(veh, hints)
    if Config.ShowRealistic == false then return nil end
    local t = type(Config.Realistic) == 'table' and Config.Realistic
    if not t then return nil end

    local key = realisticKey(veh)
    local e = key and t[key] or nil
    if type(e) ~= 'table' then return nil end

    local m = tonumber(Config.RealisticMargin)
    -- 0 é válido e quer dizer "sem faixa, só a linha do alvo"; só o que não é número, ou é
    -- negativo, cai no padrão do config
    if not m or m < 0 then m = 0.10 end
    if m > 1 then m = 1 end

    local fich = type(e.campos) == 'table' and e.campos or {}
    local orig = originals[veh] or {}
    local med = type(hints) == 'table' and type(hints.fields) == 'table' and hints.fields or nil

    local out, daClasse = {}, 0
    for _, f in ipairs(Config.Fields) do
        local alvo = tonumber(fich[f.id])
        local de, doFicha = nil, alvo ~= nil
        if alvo == nil and med then
            local c = med[f.id]
            if c then alvo = tonumber(c.med) end
        end
        if alvo == nil then
            -- nada na ficha e nada medido na classe: sem chute
        else
            if alvo ~= tonumber(fich[f.id]) then
                de = ('mediana da classe (%d carro(s) medidos neste servidor)')
                    :format(med and med[f.id] and tonumber(med[f.id].cars) or 0)
                daClasse = daClasse + 1
            else
                de = (type(e.origem) == 'table' and e.origem[f.id]) or 'ficha do carro real'
            end

            local a, b = alvo * (1 - m), alvo * (1 + m)
            local lo, hi = math.min(a, b), math.max(a, b)
            if tonumber(f.min) then lo = math.max(lo, tonumber(f.min)) end
            if tonumber(f.max) then hi = math.min(hi, tonumber(f.max)) end
            if hi < lo then lo, hi = hi, lo end

            out[f.id] = {
                alvo = alvo, lo = lo, hi = hi,
                orig = tonumber(orig[f.id]),
                de = de, doFicha = doFicha,
            }
        end
    end

    local usados = 0
    for _ in pairs(out) do usados = usados + 1 end
    if usados == 0 then return nil end

    return {
        chave = key, ref = e.ref, conf = tonumber(e.conf), de = e.de,
        fontes = type(e.fontes) == 'table' and e.fontes or {},
        margem = m, campos = out,
        daFicha = usados - daClasse, daClasse = daClasse,
    }
end

local function subDefaults(cls, name)
    local base = cls == 'CBikeHandlingData' and (Config.BikeDefaults or {}) or (Config.CCarDefaults or {})
    local ref = subRef(cls, name)
    if not ref then return base end

    local out, seen = {}, {}
    for _, c in ipairs(base) do
        local v = tonumber(ref[c.key])
        out[#out + 1] = { key = c.key, value = v ~= nil and v or c.value }
        seen[c.key] = true
    end
    for k, v in pairs(ref) do
        if not seen[k] then out[#out + 1] = { key = k, value = v } end
    end
    return out
end

local function metaFieldValue(veh, f, ref)
    local held = tuneValues[veh]
    local v = held and tonumber(held[f.id])
    if isFinite(v) then return v end

    local s = tuneOf(hashKey(veh))
    v = s and s.values and tonumber(s.values[f.id])
    if isFinite(v) then return v end

    if ref then
        local r = tonumber(ref[f.key])
        if isFinite(r) then return r end
    end

    return tonumber(f.def)
end

local function readAll(veh)
    local out = {}
    local cls = subClassOf(veh)
    local ref = subRef(cls, (handlingNameOf(veh)))

    for _, f in ipairs(Config.Fields) do
        local v
        if isMetaField(f) then
            v = metaFieldValue(veh, f, cls == f.cls and ref or nil)
        else
            v = readField(veh, f)
        end
        if isFinite(v) then out[f.id] = round6(v) end
    end

    return out
end

local function setAndVerifyTransmission(veh, requested)
    requested = tonumber(requested)
    if not isFinite(requested) then return nil end
    requested = math.floor(clamp(requested, 1, 8) + 0.5)

    SetVehicleHandlingInt(veh, 'CHandlingData', 'nInitialDriveGears', requested)
    SetVehicleHighGear(veh, requested)
    ModifyVehicleTopSpeed(veh, 0.0)

    local handling = tonumber(GetVehicleHandlingInt(veh, 'CHandlingData', 'nInitialDriveGears'))
    local highGear = tonumber(GetVehicleHighGear(veh))
    local effective = highGear or handling or requested
    if tuneValues[veh] then tuneValues[veh].nInitialDriveGears = requested end
    if appliedVeh[veh] then tuneValues[veh] = tuneValues[veh] or {}; tuneValues[veh].nInitialDriveGears = requested end

    return {
        requested = requested,
        handling = handling,
        highGear = highGear,
        currentGear = type(GetVehicleCurrentGear) == 'function' and tonumber(GetVehicleCurrentGear(veh)) or nil,
        rpm = type(GetVehicleCurrentRpm) == 'function' and tonumber(GetVehicleCurrentRpm(veh)) or nil,
        effective = effective,
        ok = effective == requested,
    }
end

local TRANSMISSION_FIELDS = {
    nInitialDriveGears = true, fInitialDriveForce = true, fInitialDriveMaxFlatVel = true,
    fDriveInertia = true, fDriveBiasFront = true,
    fClutchChangeRateScaleUpShift = true, fClutchChangeRateScaleDownShift = true,
}

local function applyValues(veh, values)
    if not isValidVehicle(veh) or type(values) ~= 'table' then return end

    local currentTune = tuneValues[veh]
    local originalGears = currentTune and tonumber(currentTune.nInitialDriveGears) or nil
    if not originalGears then originalGears = tonumber(GetVehicleHandlingInt(veh, 'CHandlingData', 'nInitialDriveGears')) end

    local applied = {}
    local vecs = {}
    local transmissionRequested
    for id, raw in pairs(values) do
        local f = FieldById[id]
        local n = tonumber(raw)
        if f and isFinite(n) then
            n = clamp(n, f.min, f.max)
            if isMetaField(f) then
                -- sem native: só entra no veículo pelo data/handling.meta, quando você Salvar
            elseif f.kind == 'float' then
                SetVehicleHandlingFloat(veh, 'CHandlingData', f.key, n + 0.0)
            elseif f.kind == 'int' then
                n = math.floor(n + 0.5)
                SetVehicleHandlingInt(veh, 'CHandlingData', f.key, n)
                if id == 'nInitialDriveGears' then transmissionRequested = n end
            else
                vecs[f.key] = vecs[f.key] or {}
                vecs[f.key][f.axis] = n
            end
            applied[id] = n
        end
    end

    for key, axes in pairs(vecs) do
        local cur = GetVehicleHandlingVector(veh, 'CHandlingData', key)
        SetVehicleHandlingVector(veh, 'CHandlingData', key,
            vector3(axes.x or cur.x, axes.y or cur.y, axes.z or cur.z))
    end

    -- Trava extra: aderência mínima nunca pode passar da máxima
    local cMax = GetVehicleHandlingFloat(veh, 'CHandlingData', 'fTractionCurveMax')
    local cMin = GetVehicleHandlingFloat(veh, 'CHandlingData', 'fTractionCurveMin')
    if cMin > cMax then
        SetVehicleHandlingFloat(veh, 'CHandlingData', 'fTractionCurveMin', cMax + 0.0)
        applied.fTractionCurveMin = cMax
    end

    -- A massa mora na física do veículo, não só no handling. Nem toda versão do client tem
    -- essa native: quando falta, o valor só pega de verdade depois de "Recriar carro".
    if Config.ForceMass and applied.fMass and MassSetter then
        MassSetter(veh, applied.fMass + 0.0)
    end

    local transmissionStatus
    for id in pairs(applied) do
        if TRANSMISSION_FIELDS[id] then
            -- Usa diretamente o valor solicitado; não depende de a leitura do handling
            -- devolver imediatamente o número que acabou de ser escrito.
            local handlingGears = tonumber(GetVehicleHandlingInt(veh, 'CHandlingData', 'nInitialDriveGears')) or 1
            local heldGears = tuneValues[veh] and tonumber(tuneValues[veh].nInitialDriveGears) or nil
            transmissionStatus = setAndVerifyTransmission(veh, transmissionRequested or heldGears or handlingGears)
            break
        end
    end

    if not tuneValues[veh] then tuneValues[veh] = {} end
    local held = tuneValues[veh]
    for id, n in pairs(applied) do held[id] = n end
    if not applied.nInitialDriveGears and originalGears then
        held.nInitialDriveGears = originalGears
    end
    return transmissionStatus
end

-- Guarda o original (uma vez) e aplica o tune salvo naquele carro. Devolve true se aplicou.
-- appliedVeh evita reler/reaplicar o mesmo carro a cada varredura.
-- O lookup é savedX (não saved): um carro também recebe o tune da handling que ele lê.
local function applySavedTo(veh)
    if not isValidVehicle(veh) then return false end
    local hash = hashKey(veh)
    if appliedVeh[veh] == hash then return false end
    if appliedVeh[veh] and appliedVeh[veh] ~= hash then
        originals[veh], tuneValues[veh], builtWith[veh] = nil, nil, nil
    end
    local s = tuneOf(hash)
    if not s or type(s.values) ~= 'table' then return false end

    if not originals[veh] then originals[veh] = readAll(veh) end
    applyValues(veh, s.values)
    appliedVeh[veh] = hash
    return true
end

local function isTuned(veh)
    if not isValidVehicle(veh) then return false end
    local s = tuneOf(hashKey(veh))
    return s ~= nil and type(s.values) == 'table'
end

exports('IsManagedVehicle', function(veh)
    return isValidVehicle(veh) and ((isOpen and currentVeh == veh) or isTuned(veh))
end)

-- Lê os valores originais do veículo e, se ele tem tune salvo (e o auto-apply está ligado),
-- aplica na hora.
local function prepareVehicle(veh)
    if not isValidVehicle(veh) then return end
    if not originals[veh] then originals[veh] = readAll(veh) end
    if Config.AutoApplySaved then applySavedTo(veh) end
end

-- ---------------------------------------------------------------- recriar o veículo

-- A recriação troca a entidade; o recálculo normal da transmissão não precisa dela.

local MOD_SLOT_COUNT = 50

local function safe(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then print('[fullmec] parte do estado do carro não copiada: ' .. tostring(err)) end
end

local function copyVehicleState(from, to)
    safe(function()
        local plate = GetVehicleNumberPlateText(from)
        if plate and plate ~= '' then
            SetVehicleNumberPlateText(to, plate)
            SetVehicleNumberPlateTextIndex(to, GetVehicleNumberPlateTextIndex(from))
        end
    end)

    safe(function()
        local primary, secondary = GetVehicleColours(from)
        SetVehicleColours(to, primary, secondary)
        local pearlescent, wheel = GetVehicleExtraColours(from)
        SetVehicleExtraColours(to, pearlescent, wheel)
        SetVehicleColourCombination(to, GetVehicleColourCombination(from))
        SetVehicleWheelType(to, GetVehicleWheelType(from))
        SetVehicleWindowTint(to, GetVehicleWindowTint(from))
        SetVehicleTyresCanBurst(to, GetVehicleTyresCanBurst(from))
    end)

    safe(function()
        SetVehicleLivery(to, GetVehicleLivery(from))
    end)

    safe(function()
        SetVehicleRoofLivery(to, GetVehicleRoofLivery(from))
    end)

    safe(function()
        local r, g, b = GetVehicleCustomPrimaryColour(from)
        SetVehicleCustomPrimaryColour(to, r, g, b)
        local r2, g2, b2 = GetVehicleCustomSecondaryColour(from)
        SetVehicleCustomSecondaryColour(to, r2, g2, b2)
        local tr, tg, tb = GetVehicleTyreSmokeColor(from)
        SetVehicleTyreSmokeColor(to, tr, tg, tb)
        local xr, xg, xb = GetVehicleXenonLightsColor(from)
        SetVehicleXenonLightsColor(to, xr, xg, xb)
    end)

    safe(function()
        -- turbo (18), fumaça de pneu (20) e xenônio (22) são mods de liga/desliga.
        -- IsVehicleModToggled NÃO existe nesta build (a error aparecia no log do client a cada
        -- "Recriar carro"): a native de verdade é IsVehicleModEnabled, e GetVehicleMod >= 0 é o
        -- plano B quando ela faltar.
        for _, mod in ipairs({ 18, 20, 22 }) do
            local on = callNative(IsVehicleModEnabled, from, mod)
            if on == nil then on = (tonumber(callNative(GetVehicleMod, from, mod)) or -1) >= 0 end
            ToggleVehicleMod(to, mod, on == true)
        end
    end)

    safe(function()
        SetVehicleModKit(to, GetVehicleModKit(from))
        for slot = 0, MOD_SLOT_COUNT - 1 do
            local mod = GetVehicleMod(from, slot)
            if mod and mod >= 0 then
                SetVehicleMod(to, slot, mod, GetVehicleModVariation(from, slot) ~= 0)
            end
        end
    end)

    safe(function()
        SetVehicleDoorsLocked(to, GetVehicleDoorLockStatus(from))
        for extra = 1, 12 do
            if DoesExtraExist(to, extra) then
                SetVehicleExtra(to, extra, not IsVehicleExtraTurnedOn(from, extra))
            end
        end
    end)

    safe(function()
        local r, g, b = GetVehicleNeonLightsColour(from)
        SetVehicleNeonLightsColour(to, r, g, b)
        for i = 0, 3 do
            SetVehicleNeonLightEnabled(to, i, IsVehicleNeonLightEnabled(from, i))
        end
    end)

    safe(function()
        SetVehicleEngineHealth(to, GetVehicleEngineHealth(from))
        SetVehiclePetrolTankHealth(to, GetVehiclePetrolTankHealth(from))
        SetVehicleFuelLevel(to, GetVehicleFuelLevel(from))
        SetVehicleDirtLevel(to, GetVehicleDirtLevel(from))
        SetVehicleEngineOn(to, GetVehicleEngineHealth(from) > 0.0, true, false)
    end)

    safe(function()
        for w = 0, 7 do
            if not IsVehicleWindowIntact(from, w) then SmashVehicleWindow(to, w) end
            if IsVehicleTyreBurst(from, w, false) then SetVehicleTyreBurst(to, w, true, 1000.0) end
        end
    end)
end

local function carryOver(from, to)
    originals[to] = originals[from] or readAll(to)
    tuneValues[to] = tuneValues[from]
    appliedVeh[to] = hashKey(to)
    applyValues(to, tuneValues[to] or readAll(to))
    originals[from] = nil
    tuneValues[from] = nil
    appliedVeh[from] = nil
end

-- Recria o veículo no mesmo lugar e aplica o tune no frame do spawn (o câmbio é montado ali).
-- Devolve o novo veículo (ou 0 se falhou). Sem parâmetro, usa o carro aberto no menu.
local function rebuildVehicle(veh)
    veh = veh or currentVeh
    if not isValidVehicle(veh) then return 0 end

    local ped = PlayerPedId()
    local model = GetEntityModel(veh)

    RequestModel(model)
    local deadline = GetGameTimer() + 6000
    while not HasModelLoaded(model) and GetGameTimer() < deadline do
        Wait(20)
    end
    if not HasModelLoaded(model) then
        SetModelAsNoLongerNeeded(model)
        return 0
    end

    local x, y, z = table.unpack(GetEntityCoords(veh))
    local heading = GetEntityHeading(veh)
    local velocity = GetEntityVelocity(veh)

    -- quem estava dentro, e em que banco
    local riders = {}
    for seat = -1, 6 do
        local occ = GetPedInVehicleSeat(veh, seat)
        if occ ~= 0 then riders[#riders + 1] = { ped = occ, seat = seat } end
    end

    local new = CreateVehicle(model, x, y, z, heading, true, false)
    local tries = 0
    while not DoesEntityExist(new) and tries < 100 do
        Wait(10)
        tries = tries + 1
    end
    SetModelAsNoLongerNeeded(model)
    if not DoesEntityExist(new) then return 0 end

    carryOver(veh, new)

    -- Os dois carros nascem exatamente no mesmo lugar. Sem tirar a colisão do velho, eles
    -- se empurram no primeiro frame e a porta do carro novo sai voando.
    NetworkRequestControlOfEntity(veh)
    SetEntityNoCollisionEntity(veh, new, false)
    SetEntityCollision(veh, false, false)

    SetVehicleOnGroundProperly(new)
    SetEntityVelocity(new, velocity)

    for _, r in ipairs(riders) do
        SetPedIntoVehicle(r.ped, new, r.seat)
    end
    if GetPedInVehicleSeat(new, -1) == 0 then
        SetPedIntoVehicle(ped, new, -1)
    end

    -- Só apaga o carro velho depois de você estar sentado no novo.
    -- Assim um erro no meio do caminho nunca te deixa em pé no meio da rua sem carro.
    local seated = false
    tries = 0
    while not seated and tries < 20 do
        Wait(25)
        tries = tries + 1
        seated = GetPedInVehicleSeat(new, -1) == ped or GetVehiclePedIsIn(ped, false) == new
    end
    if not seated then
        SetEntityAsMissionEntity(new, true, true)
        DeleteVehicle(new)
        SetEntityCollision(veh, true, true)
        return 0
    end

    copyVehicleState(veh, new)

    -- Pede o controle antes de apagar: se o carro foi criado por outro script (garagem),
    -- apagar sem o controle deixa um carro fantasma na rua.
    NetworkRequestControlOfEntity(veh)
    Wait(50)
    SetEntityAsMissionEntity(veh, true, true)
    DeleteVehicle(veh)
    SetEntityAsMissionEntity(new, true, true)

    return new
end

-- Recria e, se o menu estiver aberto para este carro, entrega o carro novo para o menu.
-- recreateTries limita a cadeia: o carro novo herda a contagem do velho, então um tune que o
-- jogo nunca monta igual não vira recriação sem fim.
local function rebuildAndTell(veh, why)
    if rebuilding or not isValidVehicle(veh) then return end
    rebuilding = true

    CreateThread(function()
        local noMenu = isOpen and currentVeh == veh
        local new = rebuildVehicle(veh)
        rebuilding = false

        if new == 0 then
            -- falhou uma vez: para de tentar este carro (recriar em loop é pior que ficar velho)
            recreateTries[veh] = MAX_RECREATE
            notify('~r~FULLMEC:~s~ não consegui recriar o carro.')
            if noMenu then SendNUIMessage({ action = 'rebuildDone', ok = false }) end
            return
        end

        -- a cadeia de recriações continua contando no carro novo, e o que o jogo montou agora
        -- são os valores que foram escritos no frame do spawn
        recreateTries[new] = (recreateTries[veh] or 0) + 1
        local montadoCom = tuneValues[new] or {}
        local copia = {}
        for k, v in pairs(montadoCom) do copia[k] = tonumber(v) end
        builtWith[new] = copia
        TriggerServerEvent('fullmec:recreated', hashKey(new), vehicleName(new), why or 'no volante')

        if noMenu then
            currentVeh = new
            SendNUIMessage({
                action = 'rebuildDone',
                ok = true,
                values = readAll(new),
                originals = originals[new],
                vehicle = { name = vehicleName(new), hash = hashKey(new) },
                mounted = { ok = true, dif = {}, auto = Config.RebuildOnDrive ~= false },
            })
        end
        notify('~g~FULLMEC:~s~ carro recriado e valores do tune reaplicados.')
    end)
end

-- ---------------------------------------------------------------- menu

-- Leitura das natives verifica valores, não a velocidade física alcançada.
local MOUNT_KEYS = {
    'fMass', 'fInitialDriveForce', 'nInitialDriveGears', 'fInitialDriveMaxFlatVel',
    'fTractionCurveMax', 'fBrakeForce', 'fSuspensionForce', 'fSteeringLock',
}

-- builtWith[veículo] = os valores com que ESTE carro foi montado quando o FULLMEC o recriou.
-- Sem isso, um carro recriado uma vez ficaria "montado" para sempre, mesmo depois de salvar
-- um tune novo nele.
local function mountedVs(veh)
    local s = tuneOf(hashKey(veh))
    if not s or type(s.values) ~= 'table' then return nil end

    local dif = {}
    for _, key in ipairs(MOUNT_KEYS) do
        local f = FieldById[key]
        local want = tonumber(s.values[key])
        local have = f and readField(veh, f)
        if want and have then
            want = clamp(want, f.min, f.max)
            if f.kind == 'int' then want = math.floor(want + 0.5) end
            if math.abs(want - have) > 0.01 then
                dif[#dif + 1] = ('%s: %s -> %s'):format(key, ('%.6g'):format(have), ('%.6g'):format(want))
            end
        end
    end
    local gears = tonumber(s.values.nInitialDriveGears)
    if gears and GetVehicleHighGear(veh) ~= math.floor(clamp(gears, 1, 8) + 0.5) then
        dif[#dif + 1] = 'limite de marchas da transmissão diferente do tune'
    end
    return #dif == 0, dif
end

-- Fechar = salvar: o ajuste que está na tela é gravado no servidor sozinho (se você mexeu
-- em algo). Sem isso, quem esquece de apertar Salvar perde o test-drive inteiro.
-- O payload é a leitura COMPLETA do carro (o valor tocado por cima): salvar com metade dos
-- campos escreveria 0 no resto do arquivo.
local function autoSaveOnClose(veh)
    local st = veh and uiState[veh]
    if not st or not st.dirty then return end
    st.dirty = false
    local vals = readAll(veh)
    for id, v in pairs(st.values) do vals[id] = v end
    TriggerServerEvent('fullmec:save', hashKey(veh), vehicleName(veh),
        vals, Config.DefaultFlags, subClassOf(veh), (handlingNameOf(veh)))
end

local function closeMenu()
    if not isOpen then return end
    local veh = currentVeh
    isOpen = false
    keepInput = false
    SetNuiFocusKeepInput(false)
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
    if Config.AutoSaveOnClose ~= false then autoSaveOnClose(veh) end
end

local function openMenu(data)
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)

    if not isValidVehicle(veh) then
        notify('~r~FULLMEC:~s~ entre em um veículo primeiro.')
        return
    end
    if Config.RequireDriverSeat and GetPedInVehicleSeat(veh, -1) ~= ped then
        notify('~r~FULLMEC:~s~ sente no banco do motorista.')
        return
    end
    if isOpen then return end

    local access = type(data) == 'table' and data or {}
    spawnInfo = type(access.spawn) == 'table' and access.spawn or nil
    if spawnInfo and hashOf(spawnInfo.model) ~= hashKey(veh) then spawnInfo = nil end
    if spawnInfo then spawnInfo.hash = hashKey(veh) end
    prepareVehicle(veh)
    currentVeh = veh
    isOpen = true

    local s = tuneOf(hashKey(veh))
    local sub = subClassOf(veh)
    local hname, hwhy = handlingNameOf(veh)
    local montadoOk, montadoDif = mountedVs(veh)
    local hnt = hintsFor(veh)
    local tune, fMotor, fFreio, tuneLabel = tuneFactors(veh)

    SetNuiFocus(true, true)
    SendNUIMessage({
        action = 'open',
        version = Config.Version,
        credit = Config.Credit,
        decor = Config.Decor ~= false,
        fields = Config.Fields,
        groups = Config.Groups,
        values = readAll(veh),
        originals = originals[veh],
        vehicle = { name = vehicleName(veh), hash = hashKey(veh) },
        handling = hname,
        handlingWhy = hwhy,
        showHandlingName = Config.ShowHandlingName ~= false,
        saved = s ~= nil,
        flags = (s and s.flags) or Config.DefaultFlags,
        sub = sub,
        subDefaults = subDefaults(sub, hname),
        hints = hnt,
        tune = tune,
        tuneF = { fm = fMotor, fb = fFreio, label = tuneLabel },
        showHints = Config.ShowRealHints ~= false,
        sug = realisticFor(veh, hnt),
        showSug = Config.ShowRealistic ~= false,
        mounted = { ok = montadoOk, dif = montadoDif or {}, auto = Config.RebuildOnDrive ~= false },
        needsRebuild = Config.NeedsRebuild,
        allowRebuild = Config.AllowRebuild ~= false,
        massNative = MassSetter ~= nil,
        -- 0 agora é válido e quer dizer "no próximo frame do jogo": o script.js junta as barras
        -- por frame (requestAnimationFrame), então arrastar continua virando UMA aplicação por
        -- frame em vez de uma native por pixel -- que era o motivo do piso de 100ms.
        applyDelayMs = math.max(0, tonumber(Config.ApplyDelayMs) or 0),
        resultHoldMs = math.max(0, tonumber(Config.ResultHoldMs) or 5000),
        canManage = access.canManage == true,
        access = access.access,
        rank = access.rank,
        rankLabel = access.rankLabel,
    })
end

RegisterCommand(Config.Command, function()
    -- o hash do carro vai junto para o servidor poder responder a ficha dele (nome de spawn
    -- e handlingId do vehicles.meta). É informação de leitura: nada aqui confia nela.
    local veh = GetVehiclePedIsIn(PlayerPedId(), false)
    TriggerServerEvent('fullmec:requestOpen', isValidVehicle(veh) and hashKey(veh) or nil)
end, false)

CreateThread(function()
    Wait(1000)
    TriggerEvent('chat:addSuggestion', '/' .. Config.Command, 'Abre o editor de handling do veículo')
end)

RegisterNetEvent('fullmec:open', openMenu)

RegisterNetEvent('fullmec:notify', function(msg)
    notify(msg)
end)

-- ---------------------------------------------------------------- callbacks do NUI

RegisterNUICallback('apply', function(data, cb)
    if isOpen and isValidVehicle(currentVeh) and type(data) == 'table' and type(data.values) == 'table' then
        local vehicleAtApply = currentVeh
        local transmission = applyValues(vehicleAtApply, data.values)

        -- memória do que a sua tela deixou no carro (é isto que o autosave do FECHAR grava)
        local st = uiState[vehicleAtApply]
        if not st then st = { values = {}, dirty = false }; uiState[vehicleAtApply] = st end
        local orig = originals[vehicleAtApply]
        local precisaRecriar = false
        for id in pairs(data.values) do
            local n = tonumber(data.values[id])
            if n and isFinite(n) then
                st.values[id] = n
                if orig and orig[id] ~= nil and math.abs(orig[id] - n) > 1e-5 then st.dirty = true end
                if REBUILD_WATCH[id] and orig and orig[id] ~= nil and math.abs(orig[id] - n) > 1e-5 then
                    precisaRecriar = true
                end
            end
        end

        -- marchas (e peso sem native) só existem no carro novo: agende a recriação,
        -- sem tirar ninguém de dentro — placa, tuning do LSCustoms, cor, neon,
        -- vidros, pneus furados, vida e combustível vão junto
        if precisaRecriar and Config.AutoRebuild ~= false
            and (recreateTries[vehicleAtApply] or 0) < MAX_RECREATE then
            autoRebuildToken = autoRebuildToken + 1
            local minha = autoRebuildToken
            CreateThread(function()
                Wait(600) -- junta arrastos seguidos em uma recriação única
                if minha ~= autoRebuildToken or rebuilding or not isValidVehicle(vehicleAtApply) then return end
                rebuildAndTell(vehicleAtApply, 'ajuste aplicado (recriação automática)')
            end)
        end
        if transmission and transmission.requested then
            local expected = transmission.requested
            CreateThread(function()
                for _, delay in ipairs({ 0, 100, 350 }) do
                    if delay > 0 then Wait(delay) else Wait(0) end
                    if not isValidVehicle(vehicleAtApply) or currentVeh ~= vehicleAtApply then return end
                    if not tuneValues[vehicleAtApply]
                        or tonumber(tuneValues[vehicleAtApply].nInitialDriveGears) ~= expected then return end
                    SetVehicleHandlingInt(vehicleAtApply, 'CHandlingData', 'nInitialDriveGears', expected)
                    SetVehicleHighGear(vehicleAtApply, expected)
                    ModifyVehicleTopSpeed(vehicleAtApply, 0.0)
                end
            end)
            transmission = setAndVerifyTransmission(vehicleAtApply, expected)
        end
        if data.full then
            -- devolve os valores REAIS que o jogo ficou com (já com as travas),
            -- incluindo o limite de marcha que a entidade aceitou.
            cb({ ok = true, values = readAll(currentVeh), transmission = transmission })
            return
        end
    end
    cb({ ok = true })
end)

RegisterNUICallback('reset', function(_, cb)
    local orig = originals[currentVeh]
    if isOpen and isValidVehicle(currentVeh) and orig then
        applyValues(currentVeh, orig)
        local st = uiState[currentVeh]
        if st then st.values, st.dirty = {}, false end
        cb({ ok = true, values = readAll(currentVeh) })
    else
        cb({ ok = false })
    end
end)

-- "Ler o carro": olha a classe e o nome do modelo (a dica da classe, que é medida nos
-- handling.meta deste servidor, e a ficha do carro real parecido quando existe uma em
-- realistic.lua) e preenche os sliders com o valor sugerido de cada campo. O client aplica
-- na hora, do mesmo jeito que arrastar a barra. É um CHUTE BOM, não uma trava: você revisa
-- e manda o que quiser por cima.
RegisterNUICallback('calibrate', function(_, cb)
    if not isOpen or not isValidVehicle(currentVeh) then cb({ ok = false }) return end

    local veh = currentVeh
    local hnt = hintsFor(veh)
    local _tune, fMotor, fFreio = tuneFactors(veh)
    local sug = realisticFor(veh, hnt)
    local sugCampos = sug and type(sug.campos) == 'table' and sug.campos or nil
    local hintFields = hnt and type(hnt.fields) == 'table' and hnt.fields or nil

    local out, usados = {}, 0
    for _, f in ipairs(Config.Fields) do
        local alvo, de = nil, nil
        local sg = sugCampos and sugCampos[f.id] or nil
        if sg and isFinite(sg.alvo) then
            alvo = tonumber(sg.alvo)
            de = 'ficha do carro real'
        elseif hintFields and hintFields[f.id] then
            alvo = tonumber(hintFields[f.id].med)
            de = ('mediana da classe (%d carro(s))'):format(tonumber(hintFields[f.id].cars) or 0)
        end
        if alvo ~= nil then
            -- o carro TUNADO merece alvo tunado: a força e o freio sobem junto com o
            -- tuning instalado (motor+câmbio+turbo / nível do freio), e o resto usa
            -- o alvo de fábrica mesmo — suspensão de corrida muda gosto, não física
            if f.id == 'fInitialDriveForce' then alvo = alvo * fMotor end
            if f.id == 'fBrakeForce' then alvo = alvo * fFreio end
            alvo = clamp(alvo, f.min, f.max)
            if f.kind == 'int' then alvo = math.floor(alvo + 0.5) else alvo = round6(alvo) end
            out[f.id] = alvo
            usados = usados + 1
        end
    end

    if usados == 0 then
        cb({ ok = false, why = 'nenhuma dica medida para esta classe e nenhuma ficha real para este modelo' })
        return
    end

    local transmission = applyValues(veh, out)
    local st = uiState[veh]
    if not st then st = { values = {}, dirty = false }; uiState[veh] = st end
    for id, v in pairs(out) do
        st.values[id] = v
        local o = originals[veh] and originals[veh][id]
        if o ~= nil and math.abs(o - v) > 1e-5 then st.dirty = true end
    end
    -- marchas podem ter mudado na calibração: a recriação automática também vale aqui
    if out.nInitialDriveGears ~= nil and originals[veh]
        and originals[veh].nInitialDriveGears ~= out.nInitialDriveGears
        and Config.AutoRebuild ~= false and (recreateTries[veh] or 0) < MAX_RECREATE then
        autoRebuildToken = autoRebuildToken + 1
        local minha = autoRebuildToken
        CreateThread(function()
            Wait(600)
            if minha ~= autoRebuildToken or rebuilding or not isValidVehicle(veh) then return end
            rebuildAndTell(veh, 'calibração (recriação automática)')
        end)
    end
    cb({ ok = true, values = readAll(veh), transmission = transmission })
end)

RegisterNUICallback('save', function(data, cb)
    if isOpen and isValidVehicle(currentVeh) and type(data) == 'table' then
        -- Salvar também aplica: o carro fica igual ao que foi gravado, mesmo com o "Ao vivo" desligado
        if type(data.values) == 'table' then applyValues(currentVeh, data.values) end
        TriggerServerEvent('fullmec:save', hashKey(currentVeh), vehicleName(currentVeh),
            data.values, data.flags, subClassOf(currentVeh), (handlingNameOf(currentVeh)))
        cb({ ok = true })

    else
        cb({ ok = false })
    end
end)

RegisterNUICallback('delete', function(_, cb)
    if isOpen and isValidVehicle(currentVeh) then
        TriggerServerEvent('fullmec:delete', hashKey(currentVeh))
    end
    cb({ ok = true })
end)


-- Abas vehicles.meta / carcols.meta. O conteúdo volta por evento (um carcols.meta de pack
-- passa fácil de 50 KB e não cabe na resposta de callback do NUI).
RegisterNUICallback('metaGet', function(data, cb)
    if isOpen and isValidVehicle(currentVeh) and type(data) == 'table' then
        TriggerServerEvent('fullmec:metaGet', data.kind, hashKey(currentVeh))
    end
    cb({ ok = true })
end)

RegisterNUICallback('metaSave', function(data, cb)
    if isOpen and isValidVehicle(currentVeh) and type(data) == 'table' and type(data.text) == 'string' then
        TriggerServerEvent('fullmec:metaSave', data.kind, hashKey(currentVeh), data.text)
    end
    cb({ ok = true })
end)

RegisterNUICallback('accessAdd', function(data, cb)
    if isOpen and type(data) == 'table' then
        TriggerServerEvent('fullmec:accessAdd', data.input)
    end
    cb({ ok = true })
end)

RegisterNUICallback('accessRemove', function(data, cb)
    if isOpen and type(data) == 'table' then
        TriggerServerEvent('fullmec:accessRemove', data.key)
    end
    cb({ ok = true })
end)

RegisterNUICallback('drive', function(data, cb)
    if isOpen then
        keepInput = type(data) == 'table' and data.enabled == true
        SetNuiFocusKeepInput(keepInput)
    end
    cb({ ok = true })
end)

RegisterNUICallback('rebuild', function(_, cb)
    if not isOpen or rebuilding or not isValidVehicle(currentVeh) then
        cb({ ok = false })
        return
    end
    if Config.AllowRebuild == false then
        cb({ ok = false })
        return
    end
    cb({ ok = true })
    rebuildAndTell(currentVeh, 'botão')
end)

RegisterNUICallback('close', function(_, cb)
    closeMenu()
    cb({ ok = true })
end)

-- ---------------------------------------------------------------- forçar a handling editada

-- Aplica o tune em TODO carro tunado que existe no mapa neste momento.
local function forceApplyAll()
    if Config.ForceHandling == false then return 0 end

    local pool = GetGamePool('CVehicle')
    if type(pool) ~= 'table' then return 0 end

    local n = 0
    for i = 1, #pool do
        local veh = pool[i]
        -- o carro aberto no menu é o único que não é tocado: a pessoa está editando ele
        if veh ~= currentVeh or not isOpen then
            if applySavedTo(veh) then n = n + 1 end
        end
    end
    return n
end

local function drifted(veh, values)
    local gears = tonumber(values.nInitialDriveGears)
    if gears and GetVehicleHighGear(veh) ~= math.floor(clamp(gears, 1, 8) + 0.5) then return true end
    for id, value in pairs(values) do
        local f = FieldById[id]
        if f and not isMetaField(f) and isFinite(tonumber(value)) then
            local want = clamp(tonumber(value), f.min, f.max)
            if f.kind == 'int' then want = math.floor(want + 0.5) end
            if id == 'fTractionCurveMin' and tonumber(values.fTractionCurveMax) then
                local maxField = FieldById.fTractionCurveMax
                want = math.min(want, clamp(tonumber(values.fTractionCurveMax), maxField.min, maxField.max))
            end
            local have = readField(veh, f)
            if isFinite(have) and math.abs(have - want) > math.max(0.001, math.abs(want) * 0.00001) then
                return true
            end
        end
    end
    return false
end

local function holdGuard()
    if Config.HoldAllCars == false or Config.ForceHandling == false then return 0 end
    local pool = GetGamePool('CVehicle')
    if type(pool) ~= 'table' then return 0 end
    local n = 0
    for _, veh in ipairs(pool) do
        if isValidVehicle(veh) and (veh ~= currentVeh or not isOpen) then
            local s = tuneOf(hashKey(veh))
            if s and type(s.values) == 'table' and drifted(veh, s.values) then
                applyValues(veh, s.values)
                n = n + 1
            end
        end
    end
    return n
end

local function needsRecreate(veh)
    local ok = mountedVs(veh)
    return ok == false
end

-- O servidor pediu (console: fullmec_verificar): diz, para cada carro tunado que eu vejo, se
-- o que o jogo montou bate com o tune salvo.
RegisterNetEvent('fullmec:verify', function()
    local pool = GetGamePool('CVehicle')
    if type(pool) ~= 'table' then return end
    local vi = {}
    for i = 1, #pool do
        local veh = pool[i]
        if isValidVehicle(veh) and not vi[hashKey(veh)] then
            local ok, dif = mountedVs(veh)
            if ok ~= nil then
                vi[hashKey(veh)] = true
                TriggerServerEvent('fullmec:mountedReport', hashKey(veh), vehicleName(veh), ok, dif or {})
            end
        end
    end
end)

-- O admin rodou fullmec_force (console): cada um de nós refaz AGORA
-- o carro que está dirigindo, se ele nasceu com a handling que o jogo montou antes do último
-- salvamento. Só o próprio carro: ninguém mexe no carro de outro jogador por aqui.
RegisterNetEvent('fullmec:forceRecreate', function()
    if Config.AllowRebuild == false or rebuilding then return end
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if not isValidVehicle(veh) or GetPedInVehicleSeat(veh, -1) ~= ped then return end
    prepareVehicle(veh)
    if isTuned(veh) and needsRecreate(veh) then rebuildAndTell(veh, 'forçado pelo admin') end
end)

-- ---------------------------------------------------------------- respostas do servidor

local function reconcileTunes(previous)
    local pool = GetGamePool('CVehicle')
    if type(pool) ~= 'table' then return end
    for _, veh in ipairs(pool) do
        if isValidVehicle(veh) then
            local hash = hashKey(veh)
            local entry = tuneOf(hash)
            if previous[hash] or entry then
                appliedVeh[veh] = nil
                if not entry then
                    if originals[veh] then applyValues(veh, originals[veh]) end
                    tuneValues[veh], builtWith[veh] = nil, nil
                elseif veh ~= currentVeh or not isOpen then
                    tuneValues[veh] = nil
                    applySavedTo(veh)
                end
                if isOpen and veh == currentVeh then
                    SendNUIMessage({ action = 'saved', value = entry ~= nil })
                    if not entry then
                        SendNUIMessage({ action = 'values', values = readAll(veh), originals = originals[veh] })
                    end
                end
            end
        end
    end
end

RegisterNetEvent('fullmec:syncAll', function(all, modelos)
    local previous = savedX
    saved = type(all) == 'table' and all or {}
    byHandling = type(modelos) == 'table' and modelos or {}
    rebuildSavedIndex()
    reconcileTunes(previous)
end)

RegisterNetEvent('fullmec:syncOne', function(hash, entry, models, handling)
    local previous = savedX
    local old = saved[hash] or savedX[hash]
    handling = type(entry) == 'table' and entry.handling or handling or (old and old.handling)
    if handling then
        for key, value in pairs(saved) do
            if value.handling == handling then saved[key] = entry or nil end
        end
        if type(models) == 'table' then byHandling[handling] = models end
        if not entry then byHandling[handling] = nil end
    end
    saved[hash] = entry or nil
    rebuildSavedIndex()
    reconcileTunes(previous)
end)

RegisterNetEvent('fullmec:saveResult', function(ok, msg)
    SendNUIMessage({ action = 'toast', text = msg, kind = ok and 'ok' or 'bad' })
end)

-- Conteúdo de vehicles.meta / carcols.meta pedido pela aba.
RegisterNetEvent('fullmec:metaData', function(kind, res)
    res = type(res) == 'table' and res or {}
    SendNUIMessage({
        action = 'metaData',
        kind = kind,
        ok = res.ok == true,
        text = res.text or '',
        info = res.info or res.why or '',
    })
end)

RegisterNetEvent('fullmec:access', function(list, text, kind)
    SendNUIMessage({ action = 'access', list = list, text = text, kind = kind })
end)

-- O dono removeu seu acesso: fecha o menu na hora (o servidor já bloqueia abrir e salvar).
RegisterNetEvent('fullmec:revoked', function()
    if isOpen then closeMenu() end
    notify('~r~FULLMEC:~s~ seu acesso foi removido.')
end)

-- O servidor acabou de rodar a passada de FORÇAR (boot, fullmec_force ou botão do menu):
-- reaplica já nos carros do mapa, sem esperar a varredura.
RegisterNetEvent('fullmec:forceReapply', function()
    appliedVeh = {}
    local n = forceApplyAll()
    if n > 0 then
        notify(('~g~FULLMEC:~s~ handling editada reaplicada em ~y~%d~s~ carro(s).'):format(n))
    end
end)

-- Start do servidor / restart do FULLMEC: o servidor acabou de regravar os arquivos e apagar
-- as duplicatas. Isto reativa na hora, sem ninguém abrir e fechar o menu: aplica o tune em todo
-- carro do mapa e refaz o carro em que a pessoa está, porque o câmbio daquele ainda foi montado
-- com os números que o jogo leu antes do restart.
RegisterNetEvent('fullmec:bootForce', function()
    local n = forceApplyAll()

    if n > 0 then
        notify(('~g~FULLMEC:~s~ handling editada reativada no start em ~y~%d~s~ carro(s).'):format(n))
    end
end)

CreateThread(function()
    while not NetworkIsPlayerActive(PlayerId()) do Wait(500) end
    TriggerServerEvent('fullmec:requestSaves')
end)

-- ---------------------------------------------------------------- vigias (leves)

-- Fecha o menu se você sair do carro; no "modo dirigir" o ESC volta para o modo edição.
CreateThread(function()
    while true do
        local wait = 500
        if isOpen and not rebuilding then
            wait = 250
            local ped = PlayerPedId()
            if not isValidVehicle(currentVeh) or GetVehiclePedIsIn(ped, false) ~= currentVeh then
                notify('~y~FULLMEC:~s~ menu fechado porque você saiu do veículo.')
                closeMenu()
            elseif keepInput then
                wait = 0
                DisableControlAction(0, 199, true)
                DisableControlAction(0, 200, true)
                if IsDisabledControlJustPressed(0, 200) then
                    keepInput = false
                    SetNuiFocusKeepInput(false)
                    SendNUIMessage({ action = 'driveOff' })
                end
            end
        end
        Wait(wait)
    end
end)

-- Aplica sozinho o tune salvo quando você assume o volante de um carro com tune,
-- e (se Config.HoldTune) reafirma os valores para outro script não resetar por cima.
local lastHold = 0
CreateThread(function()
    while true do
        Wait(500)
        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)

        if Config.AutoApplySaved and not rebuilding
            and isValidVehicle(veh) and GetPedInVehicleSeat(veh, -1) == ped and not appliedVeh[veh] then
            prepareVehicle(veh)
        end

        if Config.RebuildOnDrive ~= false and Config.AllowRebuild ~= false and not rebuilding
            and isValidVehicle(veh) and GetPedInVehicleSeat(veh, -1) == ped
            and (recreateTries[veh] or 0) < MAX_RECREATE and isTuned(veh) then
            prepareVehicle(veh)
            if needsRecreate(veh) then rebuildAndTell(veh) end
        end

        if Config.HoldTune and not rebuilding and isValidVehicle(veh)
            and GetPedInVehicleSeat(veh, -1) == ped and tuneValues[veh]
            and GetGameTimer() - lastHold > (Config.HoldEveryMs or 2000) then
            lastHold = GetGameTimer()
            if drifted(veh, tuneValues[veh]) then applyValues(veh, tuneValues[veh]) end
        end

        for v in pairs(appliedVeh) do
            if not DoesEntityExist(v) then appliedVeh[v] = nil end
        end
        for v in pairs(originals) do
            if not DoesEntityExist(v) then originals[v] = nil end
        end
        for v in pairs(tuneValues) do
            if not DoesEntityExist(v) then tuneValues[v] = nil end
        end
        for v in pairs(builtWith) do
            if not DoesEntityExist(v) then builtWith[v] = nil end
        end
        for v in pairs(recreateTries) do
            if not DoesEntityExist(v) then recreateTries[v] = nil end
        end
        for v in pairs(uiState) do
            if not DoesEntityExist(v) then uiState[v] = nil end
        end
    end
end)

-- A varredura periódica cobre entidades que não gerarem este evento no cliente.
AddEventHandler('gameEventTriggered', function(name, args)
    if Config.ForceHandling == false or rebuilding then return end
    if name ~= 'CEventNetworkEntityCreated' then return end

    local netId = tonumber(args and args[1])
    if not netId then return end

    CreateThread(function()
        for _ = 1, 10 do
            local veh = NetworkGetEntityFromNetworkId(netId)
            if DoesEntityExist(veh) then
                if IsEntityAVehicle(veh) and isTuned(veh) then applySavedTo(veh) end
                return
            end
            Wait(0)
        end
    end)
end)

-- Varredura: pega os carros que já estavam no mapa quando o script ligou (o evento acima
-- só vê o que nasce depois) e os que outro resource recriou sem avisar.
CreateThread(function()
    while true do
        local ms = math.max(500, math.floor(tonumber(Config.ForceSweepMs) or 2000))
        if Config.ForceHandling ~= false and not rebuilding and next(saved) ~= nil then
            forceApplyAll()
        end
        Wait(ms)
    end
end)

CreateThread(function()
    while true do
        Wait(math.max(100, tonumber(Config.HoldEveryMs) or 2000))
        if not rebuilding then holdGuard() end
    end
end)

-- Segurança: nunca deixa o mouse preso se o resource parar — e, fechando forçado,
-- o último ajuste que estava na tela é enviado para salvar nesta última respiração.
AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() then
        if isOpen and Config.AutoSaveOnClose ~= false then autoSaveOnClose(currentVeh) end
        SetNuiFocusKeepInput(false)
        SetNuiFocus(false, false)
    end
end)
