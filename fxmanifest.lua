fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'fullmec'
description 'FULLMEC - editor de handling in-game com menu NUI (sliders com travas, salvar, atualizar, XML)'
version '1.25.0'

shared_script 'config.lua'
client_script 'hints.lua'   -- as faixas de dica (números reais por classe); só o client lê
client_script 'realistic.lua' -- a referência do carro REAL parecida, pesquisada à mão
client_script 'client.lua'
server_script 'server.lua'

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/script.js',
    'data/handling.meta',
}

-- Override da handling original dos carros salvos no FULLMEC (o arquivo é reescrito a cada Salvar)
data_file 'HANDLING_FILE' 'data/handling.meta'
