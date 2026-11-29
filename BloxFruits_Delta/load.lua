--[[
    COKEHUB // BLOX FRUITS — RELEASE LOADER
    Recommended entry point: BOOTSTRAP.lua.

    This loader auto-detects its own raw folder URL when bootstrapped with
    loadstring(source, '@url')(). Manual override still works:

        getgenv().COKEHUB_BF_BASE_URL = 'https://raw.githubusercontent.com/USER/REPO/main/'

    Repo layout: all six files sit together in the repo root.
]]

local Env = (getgenv and getgenv()) or _G

local function SourceBaseUrl()
    if type(debug) ~= 'table' or type(debug.info) ~= 'function' then
        return nil
    end
    local ok, source = pcall(function()
        return debug.info(1, 's')
    end)
    if not ok or type(source) ~= 'string' then
        return nil
    end
    local url = string.match(source, '^@(https?://.+)$')
    if not url then
        return nil
    end
    return string.match(url, '^(.*/)[^/]+$')
end

local BASE_URL = Env.COKEHUB_BF_BASE_URL or SourceBaseUrl() or 'FILL: raw GitHub folder URL ending in /'
local FOLDER = ''
local moduleCache = Env.__COKEHUB_BF_CACHE or {}

local function Fail(message)
    print('[COKEHUB//BF LOADER ERROR] ' .. tostring(message))
    pcall(function()
        game:GetService('StarterGui'):SetCore('SendNotification', {
            Title = 'COKEHUB LOADER ERROR',
            Text = tostring(message):sub(1, 90),
            Duration = 8,
        })
    end)
    error(tostring(message), 0)
end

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

local function FetchHttpBody(url)
    local attempts = {}
    local options = {
        Url = url,
        Method = 'GET',
        Headers = { ['User-Agent'] = 'Roblox' },
    }

    local function attempt(label, fn)
        local ok, response = pcall(fn)
        if not ok then
            table.insert(attempts, label .. ': ' .. tostring(response))
            return nil
        end
        local body = ExtractBody(response)
        if body then
            return body
        end
        table.insert(attempts, label .. ': no body')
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
    if type(HttpGetAsync) == 'function' then
        local body = attempt('HttpGetAsync', function() return HttpGetAsync(url) end)
        if body then return body end
        body = attempt('HttpGetAsync(options)', function() return HttpGetAsync(options) end)
        if body then return body end
    end
    if type(request) == 'function' then
        local body = attempt('request', function() return request(options) end)
        if body then return body end
    end
    if syn and type(syn.request) == 'function' then
        local body = attempt('syn.request', function() return syn.request(options) end)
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

    local body = attempt('HttpService:GetAsync', function()
        return game:GetService('HttpService'):GetAsync(url)
    end)
    if body then
        return body
    end

    return nil, table.concat(attempts, ' | ')
end

local function HasValidBase()
    return type(BASE_URL) == 'string'
        and BASE_URL ~= ''
        and BASE_URL ~= 'FILL: raw GitHub folder URL ending in /'
        and not string.find(BASE_URL, 'FILL:', 1, true)
end

local function FetchModule(name)
    local cached = moduleCache[name]
    if type(cached) == 'string' and cached ~= '' then
        return cached
    end

    local attempts = {}

    if type(readfile) == 'function' then
        local ok, body = pcall(readfile, name)
        if ok and type(body) == 'string' and body ~= '' then
            moduleCache[name] = body
            return body
        end
        table.insert(attempts, 'readfile ' .. name .. ': unavailable')
    else
        table.insert(attempts, 'readfile: unavailable')
    end

    if HasValidBase() then
        local base = BASE_URL
        if string.sub(base, -1) ~= '/' then
            base = base .. '/'
        end
        local body, httpError = FetchHttpBody(base .. name)
        if type(body) == 'string' and body ~= '' then
            moduleCache[name] = body
            return body
        end
        table.insert(attempts, 'HTTP ' .. name .. ': ' .. tostring(httpError or 'empty body'))
    else
        table.insert(attempts, 'BASE_URL: not configured')
    end

    Fail('could not fetch ' .. name .. '. ' .. table.concat(attempts, ' | '))
end

local function CompileModule(name)
    local source = FetchModule(name)
    local compiler = loadstring or load
    if type(compiler) ~= 'function' then
        Fail('no Lua compiler available in this executor')
    end
    local chunk, err = compiler(source, '@' .. name)
    if not chunk then
        Fail('syntax error in ' .. name .. ': ' .. tostring(err))
    end
    local ok, loaded = pcall(chunk)
    if not ok then
        Fail('runtime error in ' .. name .. ': ' .. tostring(loaded))
    end
    return loaded
end

if Env.__COKEHUB_BF_RUNTIME and type(Env.__COKEHUB_BF_CLEANUP) == 'function' then
    pcall(Env.__COKEHUB_BF_CLEANUP)
end

local Data = CompileModule('data.lua')
local UI = CompileModule('ui.lua')
local Core = CompileModule('core.lua')

if type(Data) ~= 'table' then
    Fail('data.lua did not return a table')
end
if type(UI) ~= 'table' then
    Fail('ui.lua did not return a table')
end
if type(Core) ~= 'table' or type(Core.Start) ~= 'function' then
    Fail('core.lua did not return Core.Start')
end

local okPlatform, rawPlatform = pcall(function()
    return tostring(game:GetService('UserInputService'):GetPlatform())
end)
if not okPlatform then
    rawPlatform = 'PC'
end

local platform = {
    RawPlatform = rawPlatform,
    IsIOS = string.find(rawPlatform, 'IOS') ~= nil or string.find(rawPlatform, 'iOS') ~= nil,
    IsAndroid = string.find(rawPlatform, 'Android') ~= nil,
}

local okStart, runtimeOrError = pcall(Core.Start, Data, UI, platform)
if not okStart then
    Fail('Core.Start failed: ' .. tostring(runtimeOrError))
end

local runtime = runtimeOrError
Env.__COKEHUB_BF_RUNTIME = runtime
Env.__COKEHUB_BF_CLEANUP = Env.__BloxFruitsCleanup

print('[COKEHUB//BF] loader ready | ' .. tostring(runtime.Platform))
return runtime
