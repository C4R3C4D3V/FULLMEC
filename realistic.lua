-- ============================================================================
-- REALISTIC.LUA - referência REAL por carro, para a DICA do painel (1.20.0)
-- ============================================================================
-- Como cada número aqui foi obtido: procura na internet no formato
--     "realistic handling <nome do carro>"            (packs de handling realista)
--     "<carro real> curb weight / top speed / gears"  (ficha do fabricante)
-- e conversão documentada para os campos do handling.meta:
--
--   fMass                     = peso em ordem de marcha, em kg (o jogo usa kg mesmo).
--   fInitialDriveMaxFlatVel   = velocidade de topo em MPH x 1,22  (mph = valor x 0,82).
--                               Fonte: gtamods.com/wiki/Handling.meta e o fórum do cfx.
--   nInitialDriveGears        = número de marchas da ficha (se o câmbio real tem 10, o
--                               jogo não aproveita: usa-se 6 e isso é dito no "de").
--   fDriveBiasFront           = tração: 0 = traseiro, 0,5 = 4x4 igual, 0,4/0,45 =
--                               picape com trás mais pesado.
--
-- O que a ficha NÃO entrega (força, aderência, freio, direção) NÃO é inventado aqui: o
-- painel completa com a MEDIANA da classe, medida nos arquivos deste servidor
-- (hints.lua, 737 zonas). Por isso cada campo do sugestão traz um "de" dizendo de onde
-- ele veio - é para você auditar, não para confiar de cabeça.
--
-- conf = quanto o carro da internet parece com este do jogo, em %. Não é nota de "certo":
-- é a honestidade da comparação. 82% = mesmo layout mecânico; 55% = escolha por classe e
-- peso porque o addon não diz de que carro real ele é.
--
-- Isto é DICA. Nada aqui escreve no carro, no tune ou no arquivo. Se você discordar,
-- edite a linha: o painel lê este arquivo, não uma tabela escondida no código.
-- ============================================================================

Config.Realistic = {

    -- Lampadati Infernus = Lamborghini Countach (o jogo copia o Countach 25th Anniversary)
    INFERNUS = {
        ref = 'Lamborghini Countach 25th Anniversary (1989)',
        conf = 82,
        de = 'mesmo layout: V12 central-traseiro, traseira, 5 marchas manuais',
        fontes = {
            'https://en.wikipedia.org/wiki/Lamborghini_Countach',
            'https://www.automobile-catalog.com/car/1990/1371320/lamborghini_countach_25th_anniversary.html',
            'https://gtamods.com/wiki/Handling.meta',
        },
        campos = {
            fMass = 1490,                  -- 1.490 kg em ordem de marcha (3.285 lb)
            nInitialDriveGears = 5,        -- manual de 5
            fInitialDriveMaxFlatVel = 223, -- 183 mph (295 km/h) x 1,22
            fDriveBiasFront = 0,           -- tração traseira
        },
        origem = {
            fMass = 'ficha: 1.490 kg',
            nInitialDriveGears = 'ficha: 5 marchas',
            fInitialDriveMaxFlatVel = 'ficha: 183 mph x 1,22',
            fDriveBiasFront = 'ficha: traseira',
        },
    },

    -- Pegassi Bati 801 = Ducati 1199 Panigale (superbike bicilindrica)
    BATI = {
        ref = 'Ducati 1199 Panigale S (2012)',
        conf = 80,
        de = 'superbike de referência: mesmo tipo de motor (L-twin/V2), 6 marchas, ~195 cv',
        fontes = {
            'https://en.wikipedia.org/wiki/Ducati_1199',
            'https://www.motorcyclenews.com/bike-reviews/ducati/1199-panigale-s/2012/',
        },
        campos = {
            fMass = 265,                   -- 188 kg de máquina + 78 kg de piloto
            nInitialDriveGears = 6,
            fInitialDriveMaxFlatVel = 227, -- 186 mph (299 km/h) x 1,22
            fDriveBiasFront = 0,
        },
        origem = {
            fMass = 'ficha: 188 kg + piloto 78 kg',
            nInitialDriveGears = 'ficha: 6 marchas',
            fInitialDriveMaxFlatVel = 'ficha: 186 mph x 1,22',
        },
    },

    -- Kali La Sanchez = Honda CRF250R (motocross 250 4T)
    SANCHEZ = {
        ref = 'Honda CRF250R (2024)',
        conf = 74,
        de = 'moto de cross pura: 1 cilindro, 5 marchas, topo limitado pela relação',
        fontes = {
            'https://powersports.honda.com/motorcycle/motocross/crf250r',
            'https://www.dirtrider.com/tests/honda-crf250r-best-motocross-bike-3rd-place-2026/',
        },
        campos = {
            fMass = 185,                   -- 106 kg (234 lb) + 78 kg de piloto
            nInitialDriveGears = 5,
            fInitialDriveMaxFlatVel = 92,  -- 75 mph de fábrica x 1,22 (relação de cross)
            fDriveBiasFront = 0,
        },
        origem = {
            fMass = 'ficha: 106 kg + piloto 78 kg',
            nInitialDriveGears = 'ficha: 5 marchas',
            fInitialDriveMaxFlatVel = 'ficha: 75 mph x 1,22 (relação de pista)',
        },
    },

    -- wrdefbm (pack BOMBEIROS) = viatura utilitária de corpo de bombeiros sobre picape/SUV
    WRDEFBM = {
        ref = 'Ford Police/Fire Interceptor Utility (Explorer, 400 cv)',
        conf = 70,
        de = 'escolhida por classe (SUV) e pelo peso que o pack trouxe (2.750 kg); se este '
            .. 'addon é outro carro real, troque os números aqui',
        fontes = {
            'https://www.ford.com/police-vehicles/features/performance/',
            'https://www.caranddriver.com/news/a37952485/ford-explorer-quickest-police-car-sold-today/',
        },
        campos = {
            fMass = 2404,                  -- 5.300 lb em ordem de marcha
            nInitialDriveGears = 6,        -- o câmbio real tem 10; no jogo 6 cobre
            fInitialDriveMaxFlatVel = 181, -- 148 mph x 1,22
            fDriveBiasFront = 0.5,         -- AWD
        },
        origem = {
            fMass = 'ficha: 5.300 lb = 2.404 kg',
            nInitialDriveGears = 'ficha: 10 -> 6 no jogo',
            fInitialDriveMaxFlatVel = 'ficha: 148 mph x 1,22',
            fDriveBiasFront = 'ficha: AWD',
        },
    },

    -- wrrgrbm (pack BOMBEIROS) = resgate leve 4x4
    WRRGRBM = {
        ref = 'Ford F-150 4x4 de resgate (picape leve de atendimento)',
        conf = 55,
        de = 'o pack não diz que carro é; foi pareado por classe (EMERGENCY) e pelo peso de '
            .. 'fábrica (1.500 kg, que é LEVE para resgate - por isso a confiança é baixa)',
        fontes = {
            'https://en.wikipedia.org/wiki/Ford_Super_Duty',
            'https://www.portsmouthford.com/blog/ford-f450-vs-f550',
        },
        campos = {
            fMass = 2300,
            nInitialDriveGears = 6,
            fInitialDriveMaxFlatVel = 146, -- ~120 mph x 1,22
            fDriveBiasFront = 0.45,
        },
        origem = {
            fMass = 'classe picape de resgate: ~2,3 t',
            fInitialDriveMaxFlatVel = 'ficha: ~120 mph x 1,22',
            fDriveBiasFront = 'picape 4x4 com carga atrás',
        },
    },
}

-- Apelidos: o mesmo carro real serve a mais de um nome de jogo (vanilla e pack usam nomes
-- diferentes). Aponte para a chave da tabela acima em vez de duplicar número.
Config.RealisticAlias = {
    BATI801 = 'BATI',
    SANCHEZ01 = 'SANCHEZ',
    INFERNUS2 = 'INFERNUS',
}
