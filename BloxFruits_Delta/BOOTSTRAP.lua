--[[
    COKEHUB // DELTA RAW BOOTSTRAP

    ONE EDIT ONLY:
    Put your raw folder URL in RAW_BASE. It must end in /.

    Example:
    local RAW_BASE = 'https://raw.githubusercontent.com/killywilly/bloxfruits/main/'

    Then paste this entire file into Delta and run it.
    It loads load.lua, data.lua, ui.lua, core.lua and serverhop.lua.
]]

local RAW_BASE = 'https://raw.githubusercontent.com/darioquimbiurcoval34-design/IAS/main/BloxFruits_Delta/'

local Env = (getgenv and getgenv()) or _G
local BASE = Env.COKEHUB_BF_BASE_URL or RAW_BASE

if type(BASE) ~= 'string' or BASE == '' or string.find(BASE, 'FILL:', 1, true) then
    error('[COKEHUB//BOOT] set RAW_BASE to your raw GitHub folder URL ending in /', 0)
end
if string.sub(BASE, -1) ~= '/' then
    BASE = BASE .. '/'
end
Env.COKEHUB_BF_BASE_URL = BASE

local function ExtractBody(response)
    if type(response) == 'string' then
        return response ~= '' and response or nil
    end
    if type(response) == 'table' then
        if type(response.Body) == 'string' and response.Body ~= '' then
            return response.Body
        end
        if type(response.body) == 'string' and response.body ~= '' then
            return response.body
        end
        if type(response.Content) == 'string' and response.Content ~= '' then
            return response.Content
        end
    end
    return nil
end

local function Fetch(url)
    local options = {
        Url = url,
        Method = 'GET',
        Headers = { ['User-Agent'] = 'Roblox' },
    }

    local attempts = {}

    local function attempt(label, fn)
        local ok, response = pcall(fn)
        if ok then
            local body = ExtractBody(response)
            if body then
                return body
            end
            table.insert(attempts, label .. ': no body')
        else
            table.insert(attempts, label .. ': ' .. tostring(response))
        end
        return nil
    end

    if type(HttpGet) == 'function' then
        local body = attempt('HttpGet', function() return HttpGet(url) end)
        if body then return body end
    end
    if type(game.HttpGet) == 'function' then
        local body = attempt('game:HttpGet', function() return game:HttpGet(url) end)
        if body then return body end
    end
    if syn and type(syn.request) == 'function' then
        local body = attempt('syn.request', function() return syn.request(options) end)
        if body then return body end
    end
    if type(request) == 'function' then
        local body = attempt('request', function() return request(options) end)
        if body then return body end
    end
    if type(http_request) == 'function' then
        local body = attempt('http_request', function() return http_request(options) end)
        if body then return body end
    end
    if type(httpget) == 'function' then
        local body = attempt('httpget', function() return httpget(url) end)
        if body then return body end
    end
    if type(HttpGetAsync) == 'function' then
        local body = attempt('HttpGetAsync', function() return HttpGetAsync(url) end)
        if body then return body end
        body = attempt('HttpGetAsync(options)', function() return HttpGetAsync(options) end)
        if body then return body end
    end
    local body = attempt('HttpService:GetAsync', function()
        return game:GetService('HttpService'):GetAsync(url)
    end)
    if body then return body end

    error('[COKEHUB//BOOT] fetch failed for ' .. url .. ' | ' .. table.concat(attempts, ' | '), 0)
end

local function LoadRemote(name)
    local url = BASE .. name
    local source = Fetch(url)
    local compiler = loadstring or load
    if type(compiler) ~= 'function' then
        error('[COKEHUB//BOOT] no Lua compiler available', 0)
    end

    local chunk, compileError = compiler(source, '@' .. url)
    if not chunk then
        chunk, compileError = compiler(source)
    end
    if not chunk then
        error('[COKEHUB//BOOT] syntax error in ' .. name .. ': ' .. tostring(compileError), 0)
    end

    local ok, result = pcall(chunk)
    if not ok then
        error('[COKEHUB//BOOT] runtime error in ' .. name .. ': ' .. tostring(result), 0)
    end
    return result
end

LoadRemote('load.lua')
LoadRemote('serverhop.lua')

print('[COKEHUB//BOOT] ready | base ' .. BASE)
