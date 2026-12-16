script_name("Truck Helper")
script_author("AxelDevv")
script_version("3.4")

require('lib.moonloader')
local encoding = require('encoding')
encoding.default = 'CP1251'
local u8 = encoding.UTF8

local ffi = require('ffi')
local imgui = require('mimgui')
local new = imgui.new
local sampev = require('samp.events')

local fa_ok, fa = pcall(require, 'fAwesome6_solid')
if not fa_ok then fa_ok, fa = pcall(require, 'fAwesome6') end

local monet_ok, monet = pcall(require, 'MoonMonet')
local dkjson_ok, dkjson = pcall(require, 'dkjson')
local effil_ok, effil = pcall(require, 'effil')
local arz_ok, arz = pcall(require, 'android.arizona')

local IS_MOBILE = (MONET_VERSION ~= nil)
local sizeX, sizeY = getScreenResolution()
local DPI = IS_MOBILE and (MONET_DPI_SCALE or 1.0) or 1.0

local workDir = getWorkingDirectory():gsub('\\', '/')
local configDir = workDir .. '/Truck Helper'
local dbDir = configDir .. '/TruckHelperDB'
local pathSettings = configDir .. '/settings.json'
local pathWeekdays = dbDir .. '/TruckHelper_db_weekdays.json'
local pathLogs = dbDir .. '/TruckHelper_db_logs.json'
local pathTrips = dbDir .. '/TruckHelper_db_trips.json'
local pathCrates = dbDir .. '/TruckHelper_db_crates.json'
local pathHelper = workDir .. '/Truck Helper.lua'

local weekdayNames = { 'Понедельник', 'Вторник', 'Среда', 'Четверг', 'Пятница', 'Суббота', 'Воскресенье' }
local weekdayShort = { 'Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс' }

local function getRuWeekdayIndex(ts)
    local w = tonumber(os.date('%w', ts)) or 0
    return (w == 0) and 7 or w
end

local default_settings = {
    cfg = {
        time = 0, vremena = true, innavigator = true, skipdialogi = true, invzvesh = true,
        zarplata = true, larci = true, reisi = true, realtime = true, show_infobar = true,
        show_helpbar = true, show_session_only = false, auto_engine_lights = false,
        auto_gates = true, custom_dpi = DPI, autofind_dpi = false, transparent = 85
    },
    stats = { boxing = 0, zarplatas = 0, reys = 0, crates_detail = {} },
    theme = { mode = 0, moonmonet = 40703, message_color = 40703 },
    knopa = { pochinka = true, fillcar = true, dveri = true, key = true, rejim = true, domk = true, lights = true },
    windows_pos = {
        infobar = { x = sizeX * 0.82, y = sizeY * 0.35 },
        helpbar = { x = sizeX * 0.88, y = sizeY * 0.65 },
        mainmenu = { x = sizeX * 0.50, y = sizeY * 0.50 }
    }
}

local default_weekdays_db = {
    ['1'] = { money = 0, trips = 0, crates = 0 }, ['2'] = { money = 0, trips = 0, crates = 0 },
    ['3'] = { money = 0, trips = 0, crates = 0 }, ['4'] = { money = 0, trips = 0, crates = 0 },
    ['5'] = { money = 0, trips = 0, crates = 0 }, ['6'] = { money = 0, trips = 0, crates = 0 },
    ['7'] = { money = 0, trips = 0, crates = 0 }
}

local settings = {}
local historyDB = { logs = {}, weekdays = {} }
local tripsDB, cratesDB = {}, {}

local function ensureDbFolder()
    if not doesDirectoryExist(configDir) then createDirectory(configDir) end
    if not doesDirectoryExist(dbDir) then createDirectory(dbDir) end
end

local function writeJsonDb(filePath, dataTbl)
    ensureDbFolder()
    local encoded = nil
    if dkjson_ok then
        local ok, res = pcall(dkjson.encode, dataTbl, { indent = true })
        if ok then encoded = res end
    end
    if not encoded then
        local ok, res = pcall(encodeJson, dataTbl)
        if ok then encoded = res end
    end
    if not encoded then return false end
    local f = io.open(filePath, 'w')
    if not f then return false end
    f:write(encoded)
    f:close()
    return true
end

local function readJsonDb(filePath)
    if not doesFileExist(filePath) then return nil end
    local f = io.open(filePath, 'r')
    if not f then return nil end
    local raw = f:read('*a')
    f:close()
    local ok, parsed = pcall(decodeJson, raw)
    return (ok and type(parsed) == 'table') and parsed or nil
end

local function mergeDefaults(def, target)
    local changed = false
    for k, v in pairs(def) do
        if type(v) == 'table' then
            if type(target[k]) ~= 'table' then target[k] = {}; changed = true end
            if mergeDefaults(v, target[k]) then changed = true end
        elseif target[k] == nil then
            target[k] = v; changed = true
        end
    end
    return changed
end

function save() return writeJsonDb(pathSettings, settings) end

local lastDbSaveClock, dbDirty = 0, false

local function trimTable(tbl, maxLen)
    while #tbl > maxLen do table.remove(tbl) end
end

function save_history_db(force)
    trimTable(historyDB.logs, 500)
    trimTable(tripsDB, 500)
    trimTable(cratesDB, 500)
    dbDirty = true
    local nowClock = os.clock()
    if not force and (nowClock - lastDbSaveClock) < 2.0 then return true end
    lastDbSaveClock = nowClock
    dbDirty = false
    return writeJsonDb(pathLogs, historyDB.logs)
        and writeJsonDb(pathWeekdays, historyDB.weekdays)
        and writeJsonDb(pathTrips, tripsDB)
        and writeJsonDb(pathCrates, cratesDB)
end

function load_settings()
    local parsed = readJsonDb(pathSettings)
    if parsed then
        settings = parsed
        local changed = mergeDefaults(default_settings, settings)
        if settings.theme and settings.theme.moonmonet == 61951 then
            settings.theme.moonmonet = 40703
            settings.theme.message_color = 40703
            changed = true
        end
        if changed then save() end
    else
        settings = default_settings
        save()
    end
end

function load_history_db()
    local parsedLogs = readJsonDb(pathLogs)
    historyDB.logs = parsedLogs or {}
    local parsedWeekdays = readJsonDb(pathWeekdays)
    if parsedWeekdays then
        historyDB.weekdays = parsedWeekdays
        mergeDefaults(default_weekdays_db, historyDB.weekdays)
    else
        historyDB.weekdays = default_weekdays_db
    end
    tripsDB = readJsonDb(pathTrips) or {}
    cratesDB = readJsonDb(pathCrates) or {}
    if parsedLogs == nil or parsedWeekdays == nil then save_history_db(true) end
end

load_settings()
load_history_db()

-- Размеры и расчёт масштаба из старой версии (.txt)
local function calcDefaultDpi()
    local baseScale
    if IS_MOBILE and MONET_DPI_SCALE then
        baseScale = MONET_DPI_SCALE
    else
        baseScale = sizeX / 1366
    end
    local maxFitScale = (sizeX * 0.90) / 720
    local fitted = math.min(baseScale, maxFitScale)
    if fitted < 0.5 then fitted = 0.5 end
    return tonumber(string.format('%.3f', fitted))
end

if not settings.cfg.autofind_dpi then
    settings.cfg.custom_dpi = calcDefaultDpi()
    settings.cfg.autofind_dpi = true
    save()
end

local function uiScale()
    return settings.cfg.custom_dpi or 1.0
end

if not monet_ok and settings.theme.mode == 0 then
    settings.theme.mode = 1
    save()
end

local currentTab = 1
local subTab = { 1, 1, 1, 1, 1 }
local reload_script, download_helper = false, false
local updateUrl, updateVer, updateInfoText = '', '', ''

local MainMenu = new.bool(false)
local InfoBarWin = new.bool(settings.cfg.show_infobar)
local HelpBarWin = new.bool(settings.cfg.show_helpbar)
local resetMainMenuPos = false
local FoundUpdateWin = new.bool(false)

local ui_infobar = new.bool(settings.cfg.show_infobar)
local ui_helpbar = new.bool(settings.cfg.show_helpbar)
local ui_vremena = new.bool(settings.cfg.vremena)
local ui_realtime = new.bool(settings.cfg.realtime)
local ui_zarplata = new.bool(settings.cfg.zarplata)
local ui_larci = new.bool(settings.cfg.larci)
local ui_reisi = new.bool(settings.cfg.reisi)
local ui_innavigator = new.bool(settings.cfg.innavigator)
local ui_invzvesh = new.bool(settings.cfg.invzvesh)
local ui_skipdialogi = new.bool(settings.cfg.skipdialogi)
local ui_session_only = new.bool(settings.cfg.show_session_only)
local ui_auto_engine = new.bool(settings.cfg.auto_engine_lights)
local ui_auto_gates = new.bool(settings.cfg.auto_gates)
local ui_dpi = new.float(settings.cfg.custom_dpi)
local ui_transparent = new.int(settings.cfg.transparent)
local ui_theme_mode = new.int(settings.theme.mode or 0)

local ui_btn_pochinka = new.bool(settings.knopa.pochinka)
local ui_btn_fillcar = new.bool(settings.knopa.fillcar)
local ui_btn_key = new.bool(settings.knopa.key)
local ui_btn_dveri = new.bool(settings.knopa.dveri)
local ui_btn_rejim = new.bool(settings.knopa.rejim)
local ui_btn_domk = new.bool(settings.knopa.domk)
local ui_btn_lights = new.bool(settings.knopa.lights)

local logFilterType = 1
local logSearchBuf = new.char[64]('')

local sessionStats = { money = 0, crates = 0, trips = 0, crates_detail = {} }
local currentTripBuffer = { active = false, route = 'Не определён', baseSalary = 0, familyBonus = 0, bonusSalary = 0, durationSec = 0, crates = {} }
local lastTripMeta = { active = false, route = 'Маршрут не указан', durationSec = 0, baseSalary = 0, familyBonus = 0, bonusSalary = 0, crates = {} }

local weightStatus, weightPassed = 'Не пройдено', false
local onActiveShift, timerRunning = false, false
local routeDirection = 'Ожидание рейса'
local elapsedSeconds = new.int(0)
local shiftSeconds, lastSaveClock = 0, os.clock()

local themeCache = { hex = '{009EFF}', u32 = 40703, accentVec4 = imgui.ImVec4(0.0, 0.62, 1.0, 1.0) }
local mmcolor = new.float[3](0.0, 0.62, 1.0)
local msgcolor = new.float[3](0.0, 0.62, 1.0)

local function icon(name)
    return (fa_ok and fa and fa[name]) and (fa[name] .. ' ') or ''
end

local function explode_argb(argb)
    return bit.band(bit.rshift(argb, 24), 0xFF),
           bit.band(bit.rshift(argb, 16), 0xFF),
           bit.band(bit.rshift(argb, 8), 0xFF),
           bit.band(argb, 0xFF)
end

local function join_argb(a, r, g, b)
    return bit.bor(bit.bor(bit.bor(b, bit.lshift(g, 8)), bit.lshift(r, 16)), bit.lshift(a, 24))
end

local function color_to_float3(color)
    local _, r, g, b = explode_argb(color)
    return r / 255, g / 255, b / 255
end

local function syncChatColorFromArgb(argb)
    local _, r, g, b = explode_argb(argb)
    themeCache.hex = string.format('{%02X%02X%02X}', math.floor(r), math.floor(g), math.floor(b))
    themeCache.u32 = join_argb(0, r, g, b)
end

local function monetVec4(argb, alphaOverride)
    local a, r, g, b = explode_argb(argb)
    return imgui.ImVec4(r / 255, g / 255, b / 255, (alphaOverride or a) / 255)
end

function separator(number)
    local formatted = tostring(math.floor(tonumber(number) or 0)):reverse():gsub('%d%d%d', '%1 '):reverse()
    return (formatted:gsub('^%s+', ''))
end

function format_clock(sec)
    sec = tonumber(sec) or 0
    local days = math.floor(sec / 86400)
    local hours = math.floor((sec % 86400) / 3600)
    local mins = math.floor((sec % 3600) / 60)
    local s = sec % 60
    if days > 0 then return string.format('%dд %02d:%02d:%02d', days, hours, mins, s) end
    return string.format('%02d:%02d:%02d', hours, mins, s)
end

function msg(text)
    sampAddChatMessage(themeCache.hex .. '[Truck Helper]: {FFFFFF}' .. text, themeCache.u32)
end

function show_arz_notify(ntype, title, text, duration)
    duration = duration or 2500
    if IS_MOBILE then
        local styleInt = (ntype == 'success') and 1 or ((ntype == 'error') and 2 or 3)
        local bs1 = raknetNewBitStream()
        raknetBitStreamWriteInt8(bs1, 62)
        raknetBitStreamWriteInt8(bs1, 6)
        raknetBitStreamWriteBool(bs1, true)
        raknetEmulPacketReceiveBitStream(220, bs1)
        raknetDeleteBitStream(bs1)

        local jsonStr = encodeJson({ styleInt = styleInt, title = title, text = text, duration = duration })
        local bs2 = raknetNewBitStream()
        raknetBitStreamWriteInt8(bs2, 84)
        raknetBitStreamWriteInt8(bs2, 6)
        raknetBitStreamWriteInt8(bs2, 0)
        raknetBitStreamWriteInt32(bs2, #jsonStr)
        raknetBitStreamWriteString(bs2, jsonStr)
        raknetEmulPacketReceiveBitStream(220, bs2)
        raknetDeleteBitStream(bs2)
    else
        local str = ("window.executeEvent('event.notify.initialize', '[\"%s\", \"%s\", \"%s\", \"%s\"]');"):format(ntype, title, text, duration)
        local bs = raknetNewBitStream()
        raknetBitStreamWriteInt8(bs, 17)
        raknetBitStreamWriteInt32(bs, 0)
        raknetBitStreamWriteInt32(bs, #str)
        raknetBitStreamWriteString(bs, str)
        raknetEmulPacketReceiveBitStream(220, bs)
        raknetDeleteBitStream(bs)
    end
end

function openLink(link)
    if IS_MOBILE then
        pcall(function()
            local gta = ffi.load('GTASA')
            ffi.cdef[[ void _Z12AND_OpenLinkPKc(const char* link); ]]
            gta._Z12AND_OpenLinkPKc(link)
        end)
    else
        os.execute('explorer "' .. link .. '"')
    end
end

local function safeEvalMath(expr)
    local clean = expr:gsub('%s+', ''):gsub(',', '.')
    if #clean == 0 or clean:find('[^%d%+%-%*%/%%%.%(%)]') then return nil end
    local fn = load('return (' .. clean .. ')', 'calc', 't', {})
    if not fn then return nil end
    local ok, res = pcall(fn)
    if ok and type(res) == 'number' and res == res and math.abs(res) ~= math.huge then return res end
    return nil
end

function downloadToFile(url, path, callback, progressInterval)
    if not effil_ok then return end
    callback = callback or function() end
    progressInterval = progressInterval or 0.15
    local progressChannel = effil.channel(0)
    local runner = effil.thread(function(u, p, interval)
        local http = require('socket.http')
        local ltn = require('ltn12')
        local _, c, h = http.request({ method = 'HEAD', url = u })
        if c ~= 200 then return false, c end
        local total_size = h and h['content-length'] or 0
        local f = io.open(p, 'wb')
        if not f then return false, 'failed to open file' end
        local lastProg = 0
        local success, res, code = pcall(http.request, {
            method = 'GET', url = u,
            sink = function(chunk, err)
                local clock = os.clock()
                if chunk and (clock - lastProg) >= interval then
                    progressChannel:push('downloading', f:seek('end'), total_size)
                    lastProg = clock
                elseif err then
                    progressChannel:push('error', err)
                end
                return ltn.sink.file(f)(chunk, err)
            end
        })
        if not success then return false, res end
        if not res then return false, code end
        return true, total_size
    end)
    local thread = runner(url, path, progressInterval)
    lua_thread.create(function()
        while thread:status() == 'running' do
            while progressChannel:size() > 0 do
                local t, pos, tot = progressChannel:pop()
                callback(t, pos, tot)
            end
            wait(50)
        end
        if thread:status() == 'completed' then
            local ok, val = thread:get()
            callback(ok and 'finished' or 'error', val)
        else
            callback('error', 'thread failed')
        end
    end)
end

local function restartScriptSoon(delayMs)
    reload_script = true
    lua_thread.create(function()
        wait(delayMs or 200)
        thisScript():reload()
    end)
end

local function handleUpdateJson(path)
    local data = readJsonDb(path)
    if data and data.current_version and tostring(thisScript().version) ~= tostring(data.current_version) then
        updateUrl = data.update_url or ''
        updateVer = tostring(data.current_version)
        updateInfoText = tostring(data.update_info or 'Улучшения и исправления ошибок.')
        FoundUpdateWin[0] = true
        msg('Доступно обновление до версии ' .. themeCache.hex .. updateVer)
    end
end

function check_update()
    local path = configDir .. '/Update_Info.json'
    os.remove(path)
    local url = 'https://github.com/LikuurM/Arizona-Scripts/raw/refs/heads/main/Update_Info.json'
    if IS_MOBILE and effil_ok then
        downloadToFile(url, path, function(status)
            if status == 'finished' then handleUpdateJson(path) end
        end)
    elseif not IS_MOBILE then
        downloadUrlToFile(url, path, function(_, status)
            if status == 6 then handleUpdateJson(path) end
        end)
    end
end

function downloadFileFromUrlToPath(url, path)
    local function onDone(status)
        if status == 'finished' and download_helper then
            msg('Обновление загружено! Перезагрузка скрипта...')
            restartScriptSoon(300)
        elseif status == 'error' then
            msg('Ошибка при скачивании обновления.')
        end
    end
    if IS_MOBILE and effil_ok then
        downloadToFile(url, path, onDone)
    elseif not IS_MOBILE then
        downloadUrlToFile(url, path, function(_, s) onDone(s == 6 and 'finished' or 'error') end)
    end
end

local function addLogEntry(entryType, summaryText, moneyAmount, routeName, itemsText)
    local now = os.time()
    local entry = {
        ts = now, date = os.date('%d.%m.%Y', now), time = os.date('%H:%M:%S', now),
        weekday = getRuWeekdayIndex(now), type = entryType, text = summaryText,
        money = moneyAmount or 0, route = routeName or '', items = itemsText or ''
    }
    table.insert(historyDB.logs, 1, entry)
    if entryType == 'trip' then table.insert(tripsDB, 1, entry)
    elseif entryType == 'crate' then table.insert(cratesDB, 1, entry) end
    save_history_db(true)
end

local function recordWeekdayStats(moneyDelta, tripsDelta, cratesDelta)
    local wdKey = tostring(getRuWeekdayIndex(os.time()))
    if not historyDB.weekdays[wdKey] then historyDB.weekdays[wdKey] = { money = 0, trips = 0, crates = 0 } end
    local wd = historyDB.weekdays[wdKey]
    wd.money = (wd.money or 0) + (moneyDelta or 0)
    wd.trips = (wd.trips or 0) + (tripsDelta or 0)
    wd.crates = (wd.crates or 0) + (cratesDelta or 0)
    save_history_db(true)
end

local function addMoneyStat(amount)
    if amount <= 0 then return end
    settings.stats.zarplatas = (settings.stats.zarplatas or 0) + amount
    sessionStats.money = sessionStats.money + amount
    recordWeekdayStats(amount, 0, 0)
end

local function addCrateStat(crateName, count)
    count = count or 1
    if count <= 0 then return end
    settings.stats.boxing = (settings.stats.boxing or 0) + count
    sessionStats.crates = sessionStats.crates + count
    settings.stats.crates_detail = settings.stats.crates_detail or {}
    settings.stats.crates_detail[crateName] = (settings.stats.crates_detail[crateName] or 0) + count
    sessionStats.crates_detail[crateName] = (sessionStats.crates_detail[crateName] or 0) + count
    recordWeekdayStats(0, 0, count)
end

local function buildTripSummaryText(meta)
    local tripMoney = (meta.baseSalary or 0) + (meta.bonusSalary or 0)
    local routeStr = (meta.route and meta.route ~= '' and meta.route ~= 'Ожидание рейса' and meta.route ~= 'Рейс завершён')
        and meta.route or 'Маршрут не указан'
    local lootList = {}
    for cName, cQty in pairs(meta.crates or {}) do table.insert(lootList, cName .. ' x' .. tostring(cQty)) end
    local lootStr = (#lootList > 0) and (' | Лут: ' .. table.concat(lootList, ', ')) or ' | Лут: нет'
    local bonusParts = {}
    if (meta.familyBonus or 0) > 0 then table.insert(bonusParts, 'семья: +$' .. separator(meta.familyBonus)) end
    if (meta.bonusSalary or 0) > 0 then table.insert(bonusParts, 'надбавки: +$' .. separator(meta.bonusSalary)) end
    local bonusSummary = (#bonusParts > 0) and (' | ' .. table.concat(bonusParts, ', ')) or ' | надбавки: $0'
    local summary = string.format('Рейс [%s] | Время: %s | Заработано: $%s%s%s', routeStr, format_clock(meta.durationSec or 0), separator(tripMoney), bonusSummary, lootStr)
    return summary, tripMoney, routeStr, table.concat(lootList, ', ')
end

local function refreshLastTripEntry()
    if not lastTripMeta.active then return end
    local summary, tripMoney, routeStr, lootJoined = buildTripSummaryText(lastTripMeta)
    if historyDB.logs[1] and historyDB.logs[1].type == 'trip' then
        historyDB.logs[1].text, historyDB.logs[1].money, historyDB.logs[1].route, historyDB.logs[1].items = summary, tripMoney, routeStr, lootJoined
    end
    if tripsDB[1] then
        tripsDB[1].text, tripsDB[1].money, tripsDB[1].route, tripsDB[1].items = summary, tripMoney, routeStr, lootJoined
    end
    save_history_db(true)
end

local function flushCompletedTrip()
    if not currentTripBuffer.active then return end
    local cratesCopy = {}
    for k, v in pairs(currentTripBuffer.crates or {}) do cratesCopy[k] = v end
    lastTripMeta = {
        active = true, route = currentTripBuffer.route, durationSec = currentTripBuffer.durationSec,
        baseSalary = currentTripBuffer.baseSalary, familyBonus = currentTripBuffer.familyBonus,
        bonusSalary = currentTripBuffer.bonusSalary, crates = cratesCopy
    }
    local summary, tripMoney, routeStr, lootJoined = buildTripSummaryText(lastTripMeta)
    addLogEntry('trip', summary, tripMoney, routeStr, lootJoined)
    currentTripBuffer = { active = false, route = 'Не определён', baseSalary = 0, familyBonus = 0, bonusSalary = 0, durationSec = 0, crates = {} }
end

local function apply_base_style()
    local scale = uiScale()
    local style = imgui.GetStyle()
    style.WindowPadding = imgui.ImVec2(8 * scale, 8 * scale)
    style.FramePadding = imgui.ImVec2(7 * scale, 5 * scale)
    style.ItemSpacing = imgui.ImVec2(7 * scale, 5 * scale)
    style.ItemInnerSpacing = imgui.ImVec2(4 * scale, 4 * scale)
    style.TouchExtraPadding = imgui.ImVec2(2 * scale, 2 * scale)
    style.IndentSpacing = 10 * scale
    style.ScrollbarSize = (IS_MOBILE and 14 or 10) * scale
    style.GrabMinSize = 12 * scale
    style.WindowBorderSize = 1 * scale
    style.ChildBorderSize = 1 * scale
    style.PopupBorderSize = 1 * scale
    style.FrameBorderSize = 1 * scale
    style.TabBorderSize = 1 * scale
    style.WindowRounding = 10 * scale
    style.ChildRounding = 8 * scale
    style.FrameRounding = 7 * scale
    style.PopupRounding = 8 * scale
    style.ScrollbarRounding = 7 * scale
    style.GrabRounding = 7 * scale
    style.TabRounding = 7 * scale
    style.WindowTitleAlign = imgui.ImVec2(0.5, 0.5)
    style.ButtonTextAlign = imgui.ImVec2(0.5, 0.5)
end

function apply_dark_theme()
    apply_base_style()
    local alpha = (settings.cfg.transparent or 85) / 100
    local colors, clr = imgui.GetStyle().Colors, imgui.Col
    syncChatColorFromArgb(settings.theme.message_color or 40703)
    themeCache.accentVec4 = imgui.ImVec4(0.35, 0.72, 1.00, 1.00)
    colors[clr.Text] = imgui.ImVec4(1.00, 1.00, 1.00, 1.00)
    colors[clr.TextDisabled] = imgui.ImVec4(0.50, 0.50, 0.50, 1.00)
    colors[clr.WindowBg] = imgui.ImVec4(0.07, 0.07, 0.07, alpha)
    colors[clr.ChildBg] = imgui.ImVec4(0.09, 0.09, 0.10, alpha)
    colors[clr.PopupBg] = imgui.ImVec4(0.08, 0.08, 0.09, 0.96)
    colors[clr.Border] = imgui.ImVec4(0.25, 0.25, 0.27, alpha)
    colors[clr.Separator] = imgui.ImVec4(0.25, 0.25, 0.27, alpha)
    colors[clr.FrameBg] = imgui.ImVec4(0.14, 0.14, 0.15, alpha)
    colors[clr.FrameBgHovered] = imgui.ImVec4(0.24, 0.24, 0.26, alpha)
    colors[clr.FrameBgActive] = imgui.ImVec4(0.28, 0.28, 0.30, alpha)
    colors[clr.TitleBg] = imgui.ImVec4(0.10, 0.10, 0.11, alpha)
    colors[clr.TitleBgActive] = imgui.ImVec4(0.13, 0.13, 0.14, alpha)
    colors[clr.TitleBgCollapsed] = imgui.ImVec4(0.10, 0.10, 0.11, alpha)
    colors[clr.CheckMark] = imgui.ImVec4(1.00, 1.00, 1.00, 1.00)
    colors[clr.SliderGrab] = imgui.ImVec4(0.32, 0.32, 0.35, 1.00)
    colors[clr.SliderGrabActive] = imgui.ImVec4(0.48, 0.48, 0.52, 1.00)
    colors[clr.Button] = imgui.ImVec4(0.16, 0.16, 0.18, alpha)
    colors[clr.ButtonHovered] = imgui.ImVec4(0.25, 0.25, 0.28, 1.00)
    colors[clr.ButtonActive] = imgui.ImVec4(0.32, 0.32, 0.36, 1.00)
    colors[clr.Header] = imgui.ImVec4(0.20, 0.20, 0.22, alpha)
    colors[clr.HeaderHovered] = imgui.ImVec4(0.28, 0.28, 0.30, 1.00)
    colors[clr.HeaderActive] = imgui.ImVec4(0.34, 0.34, 0.36, 1.00)
end

function apply_white_theme()
    apply_base_style()
    local alpha = (settings.cfg.transparent or 85) / 100
    local colors, clr = imgui.GetStyle().Colors, imgui.Col
    syncChatColorFromArgb(settings.theme.message_color or 40703)
    themeCache.accentVec4 = imgui.ImVec4(0.05, 0.42, 0.82, 1.00)
    colors[clr.Text] = imgui.ImVec4(0.06, 0.06, 0.08, 1.00)
    colors[clr.TextDisabled] = imgui.ImVec4(0.45, 0.45, 0.48, 1.00)
    colors[clr.WindowBg] = imgui.ImVec4(0.94, 0.94, 0.95, alpha)
    colors[clr.ChildBg] = imgui.ImVec4(0.90, 0.90, 0.92, alpha)
    colors[clr.PopupBg] = imgui.ImVec4(0.95, 0.95, 0.96, 0.98)
    colors[clr.Border] = imgui.ImVec4(0.65, 0.65, 0.70, alpha)
    colors[clr.Separator] = imgui.ImVec4(0.70, 0.70, 0.75, alpha)
    colors[clr.FrameBg] = imgui.ImVec4(0.84, 0.85, 0.88, alpha)
    colors[clr.FrameBgHovered] = imgui.ImVec4(0.78, 0.84, 0.92, alpha)
    colors[clr.FrameBgActive] = imgui.ImVec4(0.70, 0.80, 0.92, alpha)
    colors[clr.TitleBg] = imgui.ImVec4(0.86, 0.87, 0.89, alpha)
    colors[clr.TitleBgActive] = imgui.ImVec4(0.82, 0.84, 0.88, alpha)
    colors[clr.TitleBgCollapsed] = imgui.ImVec4(0.86, 0.87, 0.89, alpha)
    colors[clr.CheckMark] = imgui.ImVec4(0.05, 0.45, 0.85, 1.00)
    colors[clr.SliderGrab] = imgui.ImVec4(0.05, 0.48, 0.85, 1.00)
    colors[clr.SliderGrabActive] = imgui.ImVec4(0.00, 0.38, 0.75, 1.00)
    colors[clr.Button] = imgui.ImVec4(0.80, 0.83, 0.88, alpha)
    colors[clr.ButtonHovered] = imgui.ImVec4(0.72, 0.78, 0.86, 1.00)
    colors[clr.ButtonActive] = imgui.ImVec4(0.64, 0.72, 0.84, 1.00)
    colors[clr.Header] = imgui.ImVec4(0.76, 0.81, 0.88, alpha)
    colors[clr.HeaderHovered] = imgui.ImVec4(0.68, 0.76, 0.86, 1.00)
    colors[clr.HeaderActive] = imgui.ImVec4(0.60, 0.70, 0.84, 1.00)
end

function apply_theme()
    local mode = settings.theme.mode or 0
    if mode == 1 then apply_dark_theme(); return end
    if mode == 2 then apply_white_theme(); return end
    apply_base_style()
    if monet_ok and monet then
        local aMult = (settings.cfg.transparent or 85) / 100
        local gen = monet.buildColors(settings.theme.moonmonet, 1.0, true)
        local colors, clr = imgui.GetStyle().Colors, imgui.Col
        syncChatColorFromArgb(settings.theme.moonmonet)
        themeCache.accentVec4 = monetVec4(gen.accent1.color_300, 255)
        colors[clr.Text] = monetVec4(gen.accent2.color_50, 255)
        colors[clr.TextDisabled] = monetVec4(gen.neutral1.color_500, 255)
        colors[clr.WindowBg] = monetVec4(gen.neutral1.color_900, math.floor(245 * aMult))
        colors[clr.ChildBg] = monetVec4(gen.neutral1.color_800, math.floor(210 * aMult))
        colors[clr.PopupBg] = monetVec4(gen.neutral1.color_800, 248)
        colors[clr.Border] = monetVec4(gen.accent1.color_300, 95)
        colors[clr.Separator] = monetVec4(gen.accent1.color_300, 75)
        colors[clr.FrameBg] = monetVec4(gen.accent2.color_700, 150)
        colors[clr.FrameBgHovered] = monetVec4(gen.accent2.color_600, 190)
        colors[clr.FrameBgActive] = monetVec4(gen.accent1.color_600, 210)
        colors[clr.TitleBg] = monetVec4(gen.neutral1.color_900, 255)
        colors[clr.TitleBgActive] = monetVec4(gen.accent2.color_800, 255)
        colors[clr.TitleBgCollapsed] = monetVec4(gen.neutral1.color_900, 180)
        colors[clr.CheckMark] = monetVec4(gen.accent1.color_300, 255)
        colors[clr.SliderGrab] = monetVec4(gen.accent1.color_400, 255)
        colors[clr.SliderGrabActive] = monetVec4(gen.accent1.color_200, 255)
        colors[clr.Button] = monetVec4(gen.accent1.color_600, 215)
        colors[clr.ButtonHovered] = monetVec4(gen.accent1.color_500, 255)
        colors[clr.ButtonActive] = monetVec4(gen.accent1.color_400, 255)
        colors[clr.Header] = monetVec4(gen.accent1.color_600, 180)
        colors[clr.HeaderHovered] = monetVec4(gen.accent1.color_500, 255)
        colors[clr.HeaderActive] = monetVec4(gen.accent1.color_400, 255)
    else
        apply_dark_theme()
    end
end

local navigatorRoutes = {
    x = { { 1484, 'Лас-Вентурас — Диллимор' }, { 1476, 'Лас-Вентурас — Ангел-Пайн' }, { 2166, 'Лос-Сантос — Ангел-Пайн' }, { 2227, 'Лос-Сантос — Лас-Пайсадас' } },
    y = { { 304, 'Сан-Фиерро — Лас-Пайсадас' }, { 233, 'Сан-Фиерро — Диллимор' } }
}

local knownCrates = {
    ['Ларец дальнобойщика'] = true, ['Ларец с премией'] = true, ['Super Car Box'] = true,
    ['Ларец олигарха'] = true, ['Ларец организации'] = true, ['Rare Box Yellow'] = true,
    ['Rare Box Red'] = true, ['Rare Box Blue'] = true, ['Концепткар ларец'] = true,
    ['Ларец кладоискателя'] = true
}

function sampev.onSetRaceCheckpoint(ctype, position)
    local px, py = math.floor(position.x), math.floor(position.y)
    for _, item in ipairs(navigatorRoutes.x) do
        if math.abs(px - item[1]) <= 3 then routeDirection, onActiveShift = item[2], true; return end
    end
    for _, item in ipairs(navigatorRoutes.y) do
        if math.abs(py - item[1]) <= 3 then routeDirection, onActiveShift = item[2], true; return end
    end
end

local function normalizeServerText(raw)
    if not raw then return '' end
    return tostring(raw):gsub('{%x%x%x%x%x%x%x?%x?}', ''):gsub('\194\160', ' '):gsub('%s+', ' '):gsub('^%s+', ''):gsub('%s+$', '')
end

local function hasPhrase(haystack, needle)
    if not haystack or haystack == '' then return false end
    if haystack:find(needle, 1, true) then return true end
    local ok1, c1 = pcall(u8.decode, u8, needle)
    if ok1 and c1 and c1 ~= '' and haystack:find(c1, 1, true) then return true end
    local ok2, c2 = pcall(u8, needle)
    if ok2 and c2 and c2 ~= '' and haystack:find(c2, 1, true) then return true end
    return false
end

local function matchMoneyAfter(haystack, pattern)
    if not haystack or haystack == '' then return nil end
    local m = haystack:match(pattern)
    if m then return m end
    local ok1, c1 = pcall(u8.decode, u8, pattern)
    if ok1 and c1 and c1 ~= '' then m = haystack:match(c1); if m then return m end end
    local ok2, c2 = pcall(u8, pattern)
    if ok2 and c2 and c2 ~= '' then m = haystack:match(c2); if m then return m end end
    return nil
end

local function parseMoney(rawStr)
    if not rawStr then return 0 end
    local s = tostring(rawStr):gsub('{%x%x%x%x%x%x%x?%x?}', '')
    if s:find('[Kk]') then
        local kkPart = s:match('[Kk][Kk]%s*([%d%s%.,]+)')
        local kPart = s:match('[^Kk][Kk]%s*([%d%s%.,]+)') or s:match('^[Kk]%s*([%d%s%.,]+)')
        local kkVal = kkPart and ((tonumber((kkPart:match('([%d%.,%s]+)') or ''):gsub('[^%d]', '')) or 0) * 1000000) or 0
        local kVal = kPart and ((tonumber((kPart:match('^([%d%.,%s]+)') or ''):gsub('[^%d]', '')) or 0) * 1000) or 0
        if (kkVal + kVal) > 0 then return kkVal + kVal end
    end
    local mainPart = (s:gsub('%s+', ''):match('^([%d%.,]+)') or s):gsub('[,%.]%d%d$', '')
    return tonumber(mainPart:gsub('[^%d]', '')) or 0
end

local function matchAddedItem(haystack)
    if not haystack or haystack == '' then return nil, 1 end
    local list = { haystack }
    local ok1, c1 = pcall(u8.decode, u8, haystack); if ok1 and c1 and c1 ~= '' then table.insert(list, c1) end
    local ok2, c2 = pcall(u8, haystack); if ok2 and c2 and c2 ~= '' then table.insert(list, c2) end
    for _, txt in ipairs(list) do
        local n0, q0 = txt:match("Добавлен новый предмет%s+'([^']+)%s+%((%d+)%s*шт%.?%)'")
        if n0 then return n0, tonumber(q0) or 1 end
        local n1, q1 = txt:match("добавлен предмет%s+'([^']+)'%s*%(x(%d+)%)")
        if n1 then return n1, tonumber(q1) or 1 end
        local n2, q2 = txt:match("добавлен предмет%s+'([^']+)'%s*%((%d+)%s*шт%.?%)")
        if n2 then return n2, tonumber(q2) or 1 end
        local n3 = txt:match("добавлен предмет%s+'([^']+)'")
        if n3 then return n3, 1 end
    end
    return nil, 1
end

local lastGateTriggerClock, lastWeighTriggerClock = 0, 0

local function triggerGateOpen(reasonText)
    if not settings.cfg.auto_gates then return end
    local now = os.clock()
    if (now - lastGateTriggerClock) < 3.5 then return end
    lastGateTriggerClock = now
    lua_thread.create(function()
        wait(250)
        pcall(function()
            if isCharInAnyCar(PLAYER_PED) then
                local car = storeCarCharIsInNoSave(PLAYER_PED)
                if getDriverOfCar(car) == PLAYER_PED then
                    setVirtualKeyDown(72, true); wait(80); setVirtualKeyDown(72, false)
                end
            end
        end)
        pcall(function() setVirtualKeyDown(18, true); wait(80); setVirtualKeyDown(18, false) end)
        msg('Авто-открытие ворот/шлагбаума (' .. tostring(reasonText or 'сигнал') .. ').')
    end)
end

local function triggerWeighAction()
    local now = os.clock()
    if (now - lastWeighTriggerClock) < 3.0 then return end
    lastWeighTriggerClock = now
    onActiveShift = true
    if not timerRunning and currentTripBuffer.active then timerRunning = true end
end

function sampev.onServerMessage(_, text)
    local cleanText = normalizeServerText(text)
    if cleanText == '' or cleanText:find('^%[.-%]%s*.-%[%d+%]:') or cleanText:find('^[A-Za-z0-9_]+%[%d+%]:') or hasPhrase(cleanText, 'говорит:') then return end

    if hasPhrase(cleanText, 'Вы подцепили груз') or hasPhrase(cleanText, 'Вы получили транспорт на базе') or hasPhrase(cleanText, 'Вы успешно взяли груз') or hasPhrase(cleanText, 'Доставьте груз') then
        onActiveShift, lastTripMeta.active = true, false
        currentTripBuffer = { active = true, route = routeDirection, baseSalary = 0, familyBonus = 0, bonusSalary = 0, durationSec = 0, crates = {} }
        weightStatus, weightPassed = 'Не пройдено', false
        elapsedSeconds[0], settings.cfg.time, timerRunning = 0, 0, true
    end

    if hasPhrase(cleanText, 'Взвешивание началось') then triggerWeighAction() end
    if hasPhrase(cleanText, 'шлагбаум') or hasPhrase(cleanText, 'ворота') or hasPhrase(cleanText, 'открыть ворота') then triggerGateOpen('шлагбаум/ворота') end
    if hasPhrase(cleanText, 'Взвешивание завершено') then
        weightStatus, weightPassed, onActiveShift = 'Пройдено', true, true
        show_arz_notify('success', 'Truck Helper', 'Весы пройдены!', 2000)
    end

    local itemName, itemQty = matchAddedItem(cleanText)
    if itemName then
        local qty = tonumber(itemQty) or 1
        if knownCrates[itemName] or hasPhrase(itemName, 'Ларец') or hasPhrase(itemName, 'Box') or hasPhrase(itemName, 'Ящик') then
            addCrateStat(itemName, qty); save()
            show_arz_notify('success', 'Выпал ларец!', itemName .. ' (+' .. qty .. ' шт.)', 2800)
            if currentTripBuffer.active then
                currentTripBuffer.crates[itemName] = (currentTripBuffer.crates[itemName] or 0) + qty
            elseif lastTripMeta.active then
                lastTripMeta.crates[itemName] = (lastTripMeta.crates[itemName] or 0) + qty
                refreshLastTripEntry()
            end
        end
    end

    local famBonusRaw = matchMoneyAfter(cleanText, "Улучшение семьи'?%s*,%s*%+%$?%s*(.-)%s*к общей сумме")
        or matchMoneyAfter(cleanText, "Улучшение семьи'?%s*,%s*%+%$?%s*([Kk%d%.,%s]+)")
        or matchMoneyAfter(cleanText, "Надбавка за бонус 'Улучшение семьи'%s*,%s*%+%$?%s*([Kk%d%.,%s]+)")
        or matchMoneyAfter(cleanText, "семейный бонус:%s*[%$₽]?%s*([Kk%d%.,%s]+)")
    local rawBonusLine = famBonusRaw
        or matchMoneyAfter(cleanText, "Надбавка за бонус '[^']+'%s*,%s*%+%$?%s*(.-)%s*к общей сумме")
        or matchMoneyAfter(cleanText, "Надбавка за бонус '[^']+'%s*,%s*%+%$?%s*([Kk%d%.,%s]+)")
        or matchMoneyAfter(cleanText, "Бонус зарплаты%]%s*.-%+%$?%s*([Kk%d%.,%s]+)")
        or matchMoneyAfter(cleanText, "дополнительную зарплату:%s*[%$₽]?%s*([Kk%d%.,%s]+)")
        or matchMoneyAfter(cleanText, "Дополнительная премия за рейс:%s*[%$₽]?%s*([Kk%d%.,%s]+)")
        or matchMoneyAfter(cleanText, "Бонус за навык дальнобойщика:%s*[%$₽]?%s*([Kk%d%.,%s]+)")
        or matchMoneyAfter(cleanText, "Вы получили премию:%s*[%$₽]?%s*([Kk%d%.,%s]+)")
        or matchMoneyAfter(cleanText, "Премия за рейс:%s*[%$₽]?%s*([Kk%d%.,%s]+)")
    if rawBonusLine then
        local bNum = parseMoney(rawBonusLine)
        if bNum > 0 then
            addMoneyStat(bNum)
            local target = currentTripBuffer.active and currentTripBuffer or (lastTripMeta.active and lastTripMeta or nil)
            if target then
                target.bonusSalary = (target.bonusSalary or 0) + bNum
                if famBonusRaw then target.familyBonus = (target.familyBonus or 0) + bNum end
                if not currentTripBuffer.active then refreshLastTripEntry() end
            end
            save()
        end
    end

    local rawSalary = matchMoneyAfter(cleanText, "Ваша зарплата за рейс:%s*[%$₽]?%s*([Kk%d%.,%s]+)")
        or matchMoneyAfter(cleanText, "зарплата за рейс:%s*[%$₽]?%s*([Kk%d%.,%s]+)")
    if rawSalary then
        timerRunning = false
        local tripSec = elapsedSeconds[0]
        if currentTripBuffer.active then flushCompletedTrip() end
        local num = parseMoney(rawSalary)
        addMoneyStat(num)
        settings.stats.reys = (settings.stats.reys or 0) + 1
        sessionStats.trips = sessionStats.trips + 1
        recordWeekdayStats(0, 1, 0)

        currentTripBuffer.active = true
        currentTripBuffer.route = (currentTripBuffer.route ~= 'Ожидание рейса' and currentTripBuffer.route ~= 'Не определён') and currentTripBuffer.route or routeDirection
        currentTripBuffer.baseSalary = num
        currentTripBuffer.durationSec = tripSec
        flushCompletedTrip()

        weightStatus, weightPassed, onActiveShift = 'Не пройдено', false, false
        routeDirection = 'Рейс завершён'
        save(); save_history_db(true)
        show_arz_notify('info', 'Рейс #' .. sessionStats.trips .. ' завершён', 'За: ' .. format_clock(tripSec) .. ' | $' .. separator(num), 3000)
    end

    if hasPhrase(cleanText, 'Вы закончили рабочий день') or hasPhrase(cleanText, 'Рабочий день завершён') then
        timerRunning = false; flushCompletedTrip()
        onActiveShift, weightStatus, weightPassed = false, 'Не пройдено', false
        routeDirection = 'Смена окончена'
        save(); save_history_db(true)
    end
end

function sampev.onShowDialog(id)
    if settings.cfg.skipdialogi and (id == 15558 or id == 15508) then
        if arz_ok and arz and arz.sampCloseCurrentDialogWithButton then pcall(arz.sampCloseCurrentDialogWithButton, 1)
        else sampSendDialogResponse(id, 1, -1, '') end
        return false
    end
end

local function handleDrivingStyleText(txt)
    if not txt then return false end
    if txt:find('Style: ~r~Sport!') then msg('Режим езды: {FF5252}Sport'); return true end
    if txt:find('Style: ~g~Comfort!') then msg('Режим езды: {69F0AE}Comfort'); return true end
    return false
end

function sampev.onShowTextDraw(_, data)
    if data and handleDrivingStyleText(data.text) then return false end
end

function sampev.onDisplayGameText(_, _, text)
    if handleDrivingStyleText(text) then return false end
    if text then
        if hasPhrase(text, 'взвешиван') and not weightPassed then triggerWeighAction()
        elseif hasPhrase(text, 'шлагбаум') or hasPhrase(text, 'ворот') then triggerGateOpen('GameText') end
    end
end

imgui.OnInitialize(function()
    imgui.GetIO().IniFilename = nil
    local r1, g1, b1 = color_to_float3(settings.theme.moonmonet or 40703)
    mmcolor = new.float[3](r1, g1, b1)
    local r2, g2, b2 = color_to_float3(settings.theme.message_color or 40703)
    msgcolor = new.float[3](r2, g2, b2)

    local cfgFont = imgui.ImFontConfig()
    cfgFont.MergeMode, cfgFont.PixelSnapH = true, true
    local fontSize = math.max(14, math.floor(17 * uiScale()))
    if fa_ok and fa and fa.get_font_data_base85 then
        local ranges = new.ImWchar[3](fa.min_range, fa.max_range, 0)
        imgui.GetIO().Fonts:AddFontFromMemoryCompressedBase85TTF(fa.get_font_data_base85('solid'), fontSize, cfgFont, ranges)
    end
    apply_theme()
end)

local function CenterText(text)
    local calc = imgui.CalcTextSize(text)
    imgui.SetCursorPosX((imgui.GetWindowWidth() - calc.x) * 0.5)
    imgui.Text(text)
end

local function CenterColumnText(text)
    local visible = text:match('(.+)##.+') or text
    imgui.SetCursorPosX((imgui.GetColumnOffset() + imgui.GetColumnWidth() * 0.5) - imgui.CalcTextSize(visible).x * 0.5)
    imgui.Text(text)
end

local function CenterColumnSmallButton(text)
    local visible = text:match('(.+)##.+') or text
    local btnWidth = imgui.CalcTextSize(visible).x + imgui.GetStyle().FramePadding.x * 2
    imgui.SetCursorPosX((imgui.GetColumnOffset() + imgui.GetColumnWidth() * 0.5) - btnWidth * 0.5)
    return imgui.SmallButton(text)
end

local function ToggleSwitch(label, boolPtr, onChange)
    local scale = uiScale()
    local drawList, style = imgui.GetWindowDrawList(), imgui.GetStyle()
    local swW, swH = 34 * scale, 18 * scale
    local pad, radius = 2 * scale, swH * 0.5
    local cursorPos = imgui.GetCursorScreenPos()
    local textSize = imgui.CalcTextSize(label)
    local totalW = swW + style.ItemInnerSpacing.x + textSize.x
    local totalH = math.max(swH, textSize.y)

    imgui.PushID(label)
    local clicked = imgui.InvisibleButton('##toggle', imgui.ImVec2(totalW, totalH))
    local hovered = imgui.IsItemHovered()
    if clicked then
        boolPtr[0] = not boolPtr[0]
        if onChange then onChange(boolPtr[0]) end
    end

    local isOn = boolPtr[0]
    local swY = cursorPos.y + (totalH - swH) * 0.5
    local bgCol = isOn
        and imgui.GetColorU32Vec4(hovered and imgui.ImVec4(math.min(1, themeCache.accentVec4.x * 1.1), math.min(1, themeCache.accentVec4.y * 1.1), math.min(1, themeCache.accentVec4.z * 1.1), 1.0) or themeCache.accentVec4)
        or imgui.GetColorU32Vec4(hovered and imgui.ImVec4(0.34, 0.36, 0.40, 1.0) or imgui.ImVec4(0.24, 0.26, 0.30, 1.0))

    drawList:AddRectFilled(imgui.ImVec2(cursorPos.x, swY), imgui.ImVec2(cursorPos.x + swW, swY + swH), bgCol, radius)
    drawList:AddCircleFilled(imgui.ImVec2(isOn and (cursorPos.x + swW - radius) or (cursorPos.x + radius), swY + radius), radius - pad, imgui.GetColorU32Vec4(imgui.ImVec4(1, 1, 1, 1)), 20)
    drawList:AddText(imgui.ImVec2(cursorPos.x + swW + style.ItemInnerSpacing.x, cursorPos.y + (totalH - textSize.y) * 0.5), imgui.GetColorU32Vec4(style.Colors[imgui.Col.Text]), label)
    imgui.PopID()
    return clicked
end

local function DrawSubTabs(tabId, items)
    local scale = uiScale()
    local spacing = 7 * scale
    local subW = (imgui.GetContentRegionAvail().x - spacing * (#items - 1)) / #items
    local subH = 28 * scale
    for i, item in ipairs(items) do
        if i > 1 then imgui.SameLine(0, spacing) end
        if subTab[tabId] == item.id then
            imgui.PushStyleColor(imgui.Col.Button, themeCache.accentVec4)
            imgui.PushStyleColor(imgui.Col.Text, imgui.ImVec4(0.05, 0.07, 0.10, 1.00))
        else
            imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.15, 0.17, 0.21, 0.85))
            imgui.PushStyleColor(imgui.Col.Text, imgui.ImVec4(0.82, 0.85, 0.90, 1.00))
        end
        if imgui.Button(item.label, imgui.ImVec2(subW, subH)) then subTab[tabId] = item.id end
        imgui.PopStyleColor(2)
    end
    imgui.Spacing()
end

local function RenderTab1()
    local scale = uiScale()
    DrawSubTabs(1, { { id = 1, label = icon('COINS') .. u8'Сводка и таймер' }, { id = 2, label = icon('DESKTOP') .. u8'Настройка HUD' } })
    if subTab[1] == 1 then
        if imgui.BeginChild('##Tab1Sub1', imgui.ImVec2(0, 0), true) then
            CenterText(icon('COINS') .. u8'Сводка заработка и лута'); imgui.Separator()
            imgui.Columns(2, '##summary_cols', false)
            imgui.TextColored(themeCache.accentVec4, icon('CLOCK') .. u8'Текущая сессия')
            imgui.Text(icon('SACK_DOLLAR') .. u8'Заработано: $' .. separator(sessionStats.money))
            imgui.Text(icon('ROAD') .. u8'Рейсов: ' .. tostring(sessionStats.trips))
            imgui.Text(icon('BOX') .. u8'Ларцов: ' .. tostring(sessionStats.crates) .. u8(' шт.'))
            imgui.NextColumn()
            imgui.TextColored(imgui.ImVec4(0.42, 0.92, 0.55, 1.0), icon('CHART_LINE') .. u8'За всё время')
            imgui.Text(icon('SACK_DOLLAR') .. u8'Заработано: $' .. separator(settings.stats.zarplatas))
            imgui.Text(icon('ROAD') .. u8'Рейсов: ' .. tostring(settings.stats.reys))
            imgui.Text(icon('BOX') .. u8'Ларцов: ' .. tostring(settings.stats.boxing) .. u8(' шт.'))
            imgui.Columns(1)

            if settings.stats.crates_detail and next(settings.stats.crates_detail) ~= nil then
                imgui.Separator()
                local parts = {}
                for k, v in pairs(settings.stats.crates_detail) do table.insert(parts, k .. ': ' .. tostring(v)) end
                imgui.TextWrapped(u8('Ларцы: ' .. table.concat(parts, ' | ')))
            end

            imgui.Separator()
            imgui.TextWrapped(icon('ROUTE') .. u8'Маршрут: ' .. u8(routeDirection) .. u8('  |  Таймер: ') .. u8(format_clock(elapsedSeconds[0])))
            imgui.Spacing()

            local sp = 7 * scale
            local w = (imgui.GetContentRegionAvail().x - sp * 3) / 4
            local h = 34 * scale
            if imgui.Button(timerRunning and (icon('PAUSE') .. u8'Пауза') or (icon('PLAY') .. u8'Старт'), imgui.ImVec2(w, h)) then timerRunning = not timerRunning end
            imgui.SameLine(0, sp)
            if imgui.Button(icon('ROTATE_LEFT') .. u8'Таймер: 0', imgui.ImVec2(w, h)) then
                elapsedSeconds[0], settings.cfg.time, timerRunning = 0, 0, false; save(); msg('Секундомер обнулён.')
            end
            imgui.SameLine(0, sp)
            if imgui.Button(icon('BROOM') .. u8'Сброс сессии', imgui.ImVec2(w, h)) then
                sessionStats = { money = 0, crates = 0, trips = 0, crates_detail = {} }; msg('Статистика текущей сессии обнулена!')
            end
            imgui.SameLine(0, sp)
            if imgui.Button(icon('TRASH_CAN') .. u8'Сброс всего', imgui.ImVec2(w, h)) then
                settings.stats = { boxing = 0, zarplatas = 0, reys = 0, crates_detail = {} }
                sessionStats = { money = 0, crates = 0, trips = 0, crates_detail = {} }
                save(); msg('Вся статистика полностью очищена!')
            end
            imgui.EndChild()
        end
    elseif imgui.BeginChild('##Tab1Sub2', imgui.ImVec2(0, 0), true) then
        CenterText(icon('DESKTOP') .. u8'Настройка инфобара'); imgui.Separator()
        ToggleSwitch(u8'Показывать инфобар на экране', ui_infobar, function(v) settings.cfg.show_infobar, InfoBarWin[0] = v, v; save() end)
        imgui.SameLine(0, 14 * scale)
        ToggleSwitch(u8'Только текущая сессия', ui_session_only, function(v) settings.cfg.show_session_only = v; save() end)
        imgui.Separator()

        imgui.Columns(2, '##hud_cols', false)
        ToggleSwitch(u8'Секундомер рейса', ui_vremena, function(v) settings.cfg.vremena = v; save() end)
        ToggleSwitch(u8'Текущее время', ui_realtime, function(v) settings.cfg.realtime = v; save() end)
        ToggleSwitch(u8'Заработок ($)', ui_zarplata, function(v) settings.cfg.zarplata = v; save() end)
        ToggleSwitch(u8'Счётчик ларцов', ui_larci, function(v) settings.cfg.larci = v; save() end)
        imgui.NextColumn()
        ToggleSwitch(u8'Количество рейсов', ui_reisi, function(v) settings.cfg.reisi = v; save() end)
        ToggleSwitch(u8'Навигатор маршрута', ui_innavigator, function(v) settings.cfg.innavigator = v; save() end)
        ToggleSwitch(u8'Статус взвешивания', ui_invzvesh, function(v) settings.cfg.invzvesh = v; save() end)
        imgui.Columns(1)
        imgui.EndChild()
    end
end

local function RenderTab2()
    local scale = uiScale()
    DrawSubTabs(2, {
        { id = 1, label = icon('CHART_COLUMN') .. u8'Аналитика' },
        { id = 2, label = icon('ROAD') .. u8'Рейсы (' .. tostring(#tripsDB) .. ')' },
        { id = 3, label = icon('BOX') .. u8'Ларцы (' .. tostring(#cratesDB) .. ')' },
        { id = 4, label = icon('CLOCK_ROTATE_LEFT') .. u8'Все логи (' .. tostring(#historyDB.logs) .. ')' }
    })
    if subTab[2] == 1 then
        imgui.BeginChild('##Tab2Analytics', imgui.ImVec2(0, 0), true)
        local totalTrips, totalMoney = settings.stats.reys or 0, settings.stats.zarplatas or 0
        local avgPerTrip = (totalTrips > 0) and math.floor(totalMoney / totalTrips) or 0
        local bestDayIdx, bestDayMoney = 1, 0
        for d = 1, 7 do
            local wdData = historyDB.weekdays[tostring(d)]
            if wdData and (wdData.money or 0) > bestDayMoney then bestDayMoney, bestDayIdx = wdData.money, d end
        end

        imgui.Columns(3, '##analytics_kpi', false)
        imgui.TextColored(themeCache.accentVec4, u8'Средняя / рейс:'); imgui.Text('$' .. separator(avgPerTrip))
        imgui.NextColumn()
        imgui.TextColored(imgui.ImVec4(0.42, 0.92, 0.55, 1.0), u8'Лучший день:')
        imgui.Text(bestDayMoney > 0 and (u8(weekdayNames[bestDayIdx]) .. ' ($' .. separator(bestDayMoney) .. ')') or u8'Нет данных')
        imgui.NextColumn()
        imgui.TextColored(imgui.ImVec4(1.0, 0.80, 0.35, 1.0), u8'Записей в БД:'); imgui.Text(tostring(#historyDB.logs) .. u8(' шт.'))
        imgui.Columns(1); imgui.Spacing()

        if imgui.BeginTable('##WeekdaysTable', 5, imgui.TableFlags.Borders + imgui.TableFlags.RowBg + imgui.TableFlags.SizingStretchSame) then
            for _, col in ipairs({ u8'День', u8'Прибыль', u8'Рейсов', u8'Средняя', u8'Ларцов' }) do imgui.TableSetupColumn(col) end
            imgui.TableHeadersRow()
            local todayIdx = getRuWeekdayIndex(os.time())
            for d = 1, 7 do
                local wd = historyDB.weekdays[tostring(d)] or { money = 0, trips = 0, crates = 0 }
                local dMoney, dTrips, dCrates = wd.money or 0, wd.trips or 0, wd.crates or 0
                imgui.TableNextRow()
                imgui.TableNextColumn(); imgui.Text(u8(weekdayNames[d] .. (d == todayIdx and ' *' or '')))
                imgui.TableNextColumn(); imgui.Text('$' .. separator(dMoney))
                imgui.TableNextColumn(); imgui.Text(tostring(dTrips))
                imgui.TableNextColumn(); imgui.Text('$' .. separator((dTrips > 0) and math.floor(dMoney / dTrips) or 0))
                imgui.TableNextColumn(); imgui.Text(tostring(dCrates))
            end
            imgui.EndTable()
        end
        imgui.EndChild()
    else
        local sourceList = (subTab[2] == 2) and tripsDB or ((subTab[2] == 3) and cratesDB or historyDB.logs)
        imgui.BeginChild('##Tab2DbLogs', imgui.ImVec2(0, 0), true)
        local fBtnW, fBtnH = 86 * scale, 28 * scale
        for i, flt in ipairs({ { id = 1, label = u8'Все' }, { id = 2, label = u8'Рейсы' }, { id = 3, label = u8'Ларцы' } }) do
            if i > 1 then imgui.SameLine(0, 5 * scale) end
            if logFilterType == flt.id then
                imgui.PushStyleColor(imgui.Col.Button, themeCache.accentVec4)
                imgui.PushStyleColor(imgui.Col.Text, imgui.ImVec4(0.05, 0.07, 0.10, 1.00))
            else
                imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.16, 0.18, 0.22, 0.90))
                imgui.PushStyleColor(imgui.Col.Text, imgui.ImVec4(0.88, 0.90, 0.95, 1.00))
            end
            if imgui.Button(flt.label, imgui.ImVec2(fBtnW, fBtnH)) then logFilterType = flt.id end
            imgui.PopStyleColor(2)
        end

        imgui.SameLine(0, 7 * scale)
        local clearBtnW = 115 * scale
        imgui.PushItemWidth(math.max(120 * scale, imgui.GetContentRegionAvail().x - clearBtnW - 7 * scale))
        imgui.InputTextWithHint('##LogSearch', u8'Поиск по логу...', logSearchBuf, 64)
        imgui.PopItemWidth()

        imgui.SameLine(0, 7 * scale)
        if imgui.Button(icon('TRASH_CAN') .. u8'Очистить БД', imgui.ImVec2(clearBtnW, fBtnH)) then imgui.OpenPopup('##confirm_clear_db') end

        imgui.SetNextWindowPos(imgui.ImVec2(sizeX * 0.5, sizeY * 0.5), imgui.Cond.Always, imgui.ImVec2(0.5, 0.5))
        if imgui.BeginPopupModal('##confirm_clear_db', nil, imgui.WindowFlags.AlwaysAutoResize + imgui.WindowFlags.NoTitleBar) then
            CenterText(icon('TRIANGLE_EXCLAMATION') .. u8'Очистить базу данных логов и дней?'); imgui.Spacing()
            if imgui.Button(icon('CIRCLE_XMARK') .. u8'Отмена', imgui.ImVec2(140 * scale, 30 * scale)) then imgui.CloseCurrentPopup() end
            imgui.SameLine()
            if imgui.Button(icon('TRASH_CAN') .. u8'Очистить', imgui.ImVec2(140 * scale, 30 * scale)) then
                historyDB.logs, tripsDB, cratesDB = {}, {}, {}
                for d = 1, 7 do historyDB.weekdays[tostring(d)] = { money = 0, trips = 0, crates = 0 } end
                save_history_db(true); msg('База данных логов и статистики по дням очищена!'); imgui.CloseCurrentPopup()
            end
            imgui.EndPopup()
        end

        imgui.Spacing()
        imgui.BeginChild('##LogsScrollRegion', imgui.ImVec2(0, 0), true)
        local searchQuery = ffi.string(logSearchBuf):lower()
        local shownCount = 0
        for _, entry in ipairs(sourceList) do
            local passType = (logFilterType == 1)
                or (logFilterType == 2 and entry.type == 'trip')
                or (logFilterType == 3 and (entry.type == 'crate' or (entry.items ~= nil and entry.items ~= '' and entry.items ~= 'Без ларцов')))
            local prefix = string.format('[%s | %s %s] ', entry.time or '00:00:00', entry.date or '', weekdayShort[entry.weekday or 1] or '')
            local passSearch = (#searchQuery == 0) or u8(prefix .. (entry.text or '')):lower():find(searchQuery, 1, true) ~= nil
            if passType and passSearch then
                shownCount = shownCount + 1
                local textColor = (entry.type == 'trip') and imgui.ImVec4(0.45, 0.95, 0.55, 1.0)
                    or ((entry.type == 'crate') and imgui.ImVec4(1.0, 0.82, 0.35, 1.0)
                    or ((entry.type == 'bonus') and imgui.ImVec4(0.45, 0.88, 1.0, 1.0) or imgui.ImVec4(0.95, 0.95, 0.95, 1.0)))
                imgui.TextColored(imgui.ImVec4(0.55, 0.80, 1.0, 1.0), u8(prefix))
                imgui.SameLine(0, 0)
                imgui.TextColored(textColor, u8(entry.text or ''))
            end
        end
        if shownCount == 0 then CenterText(u8'Записи в логе отсутствуют.') end
        imgui.EndChild(); imgui.EndChild()
    end
end

local function RenderTab3()
    imgui.BeginChild('##Tab3Buttons', imgui.ImVec2(0, 0), true)
    CenterText(icon('MOBILE_SCREEN') .. u8'Панель быстрых команд'); imgui.Separator()
    ToggleSwitch(u8'Показывать панель кнопок на экране', ui_helpbar, function(v) settings.cfg.show_helpbar, HelpBarWin[0] = v, v; save() end)
    imgui.Separator()
    imgui.Columns(2, '##btn_cols', false)
    ToggleSwitch(icon('WRENCH') .. u8'Починка (/repcar)', ui_btn_pochinka, function(v) settings.knopa.pochinka = v; save() end)
    ToggleSwitch(icon('GAS_PUMP') .. u8'Заправка (/fillcar)', ui_btn_fillcar, function(v) settings.knopa.fillcar = v; save() end)
    ToggleSwitch(icon('KEY') .. u8'Ключи (/key)', ui_btn_key, function(v) settings.knopa.key = v; save() end)
    ToggleSwitch(icon('DOOR_OPEN') .. u8'Двери (/lock)', ui_btn_dveri, function(v) settings.knopa.dveri = v; save() end)
    imgui.NextColumn()
    ToggleSwitch(icon('GAUGE_HIGH') .. u8'Режим (/style)', ui_btn_rejim, function(v) settings.knopa.rejim = v; save() end)
    ToggleSwitch(icon('BLINDS_RAISED') .. u8'Домкрат (/domkrat)', ui_btn_domk, function(v) settings.knopa.domk = v; save() end)
    ToggleSwitch(icon('LIGHTBULB') .. u8'Фары (/lights)', ui_btn_lights, function(v) settings.knopa.lights = v; save() end)
    imgui.Columns(1); imgui.EndChild()
end

local function RenderTab4()
    DrawSubTabs(4, { { id = 1, label = icon('DOOR_OPEN') .. u8'Ворота и рейсы' }, { id = 2, label = icon('KEY') .. u8'Авто и диалоги' } })
    imgui.BeginChild('##Tab4Auto', imgui.ImVec2(0, 0), true)
    if subTab[4] == 1 then
        CenterText(icon('DOOR_OPEN') .. u8'Ворота, шлагбаумы и контроль рейсов'); imgui.Separator()
        ToggleSwitch(icon('DOOR_OPEN') .. u8'Авто-открытие ворот и шлагбаумов', ui_auto_gates, function(v)
            settings.cfg.auto_gates = v; save(); msg('Авто-открытие ворот/шлагбаумов ' .. (v and 'включено.' or 'выключено.'))
        end)
        imgui.Spacing(); imgui.TextWrapped(u8'Автоматически отслеживает чекпоинты маршрутов, статус взвешивания и выпадение ларцов.')
    else
        CenterText(icon('BOLT') .. u8'Транспорт и диалоги'); imgui.Separator()
        ToggleSwitch(icon('FORWARD') .. u8'Скип лишних диалогов дальнобойщика', ui_skipdialogi, function(v)
            settings.cfg.skipdialogi = v; save(); msg('Скип лишних диалогов ' .. (v and 'включён.' or 'выключен.'))
        end)
        ToggleSwitch(icon('KEY') .. u8'Авто-запуск двигателя и фар при посадке', ui_auto_engine, function(v)
            settings.cfg.auto_engine_lights = v; save(); msg('Авто-запуск двигателя и фар ' .. (v and 'включён.' or 'выключен.'))
        end)
    end
    imgui.EndChild()
end

local function RenderTab5()
    local scale = uiScale()
    DrawSubTabs(5, { { id = 1, label = icon('PALETTE') .. u8'Инфо и тема' }, { id = 2, label = icon('MAXIMIZE') .. u8'Система и размер' } })
    if subTab[5] == 1 then
        local availH = imgui.GetContentRegionAvail().y
        local infoH = math.max(126 * scale, availH * 0.38)
        local uiH = math.max(142 * scale, availH - infoH - 7 * scale)

        if imgui.BeginChild('##AboutInfoBlock', imgui.ImVec2(0, infoH), true) then
            CenterText(icon('CIRCLE_INFO') .. u8'Дополнительная информация о хелпере'); imgui.Separator()
            imgui.Text(icon('USER') .. u8'Разработчик: AxelDevv  |  ' .. icon('CODE_BRANCH') .. u8'Версия: ' .. tostring(thisScript().version))
            imgui.Text(icon('TERMINAL') .. u8'Команды: /db — меню, /calc [пример] — калькулятор, /fixsize — сброс размера')
            imgui.Text(icon('HEADSET') .. u8'Техническая поддержка: '); imgui.SameLine()
            if imgui.SmallButton(u8'Telegram') then openLink('https://t.me/Jake_S2') end
            imgui.SameLine(); imgui.Text('/'); imgui.SameLine()
            if imgui.SmallButton(u8'BlastHack') then openLink('https://www.blast.hk/threads/217684/') end
            imgui.EndChild()
        end
        imgui.Spacing()

        if imgui.BeginChild('##AboutUiBlock', imgui.ImVec2(0, uiH), true) then
            CenterText(icon('PALETTE') .. u8'Настройки интерфейса'); imgui.Separator()
            imgui.Columns(3, '##ui_settings_cols', true)
            CenterColumnText(icon('BRUSH') .. u8'Тема')
            if monet_ok then
                local function applyMonet()
                    local argb = join_argb(0, mmcolor[0] * 255, mmcolor[1] * 255, mmcolor[2] * 255)
                    settings.theme.mode, ui_theme_mode[0] = 0, 0
                    settings.theme.moonmonet, settings.theme.message_color = argb, argb
                    msgcolor[0], msgcolor[1], msgcolor[2] = color_to_float3(argb)
                    apply_theme(); save()
                end
                if imgui.RadioButtonIntPtr(u8' Custom', ui_theme_mode, 0) then applyMonet() end
                imgui.SameLine()
                if imgui.ColorEdit3('##mm_color_picker', mmcolor, imgui.ColorEditFlags.NoInputs) and ui_theme_mode[0] == 0 then applyMonet() end
            elseif imgui.RadioButtonIntPtr(u8' Custom', ui_theme_mode, 0) then
                ui_theme_mode[0] = settings.theme.mode; msg('Установите библиотеку MoonMonet!')
            end
            if imgui.RadioButtonIntPtr(u8' Dark Theme', ui_theme_mode, 1) then settings.theme.mode = 1; save(); apply_dark_theme() end
            if imgui.RadioButtonIntPtr(u8' White Theme', ui_theme_mode, 2) then settings.theme.mode = 2; save(); apply_white_theme() end

            imgui.NextColumn()
            CenterColumnText(icon('DROPLET') .. u8'Прозрачность')
            imgui.PushItemWidth(imgui.GetColumnWidth() - 14 * scale)
            imgui.SliderInt('##slider_transparent', ui_transparent, 20, 100, '%d%%')
            imgui.PopItemWidth()
            if settings.cfg.transparent ~= ui_transparent[0] and CenterColumnSmallButton(icon('CIRCLE_ARROW_RIGHT') .. u8'Применить##apply_alpha') then
                settings.cfg.transparent = ui_transparent[0]; save(); apply_theme()
            end

            imgui.NextColumn()
            CenterColumnText(icon('MESSAGE') .. u8'Цвет сообщений')
            if ui_theme_mode[0] == 0 then
                CenterColumnText(u8'Дублирование Custom')
                CenterColumnText(u8'Менять в Dark/White')
            else
                imgui.SetCursorPosX(imgui.GetColumnOffset() + (imgui.GetColumnWidth() - 24 * scale) * 0.5)
                if imgui.ColorEdit3('##msg_color_picker', msgcolor, imgui.ColorEditFlags.NoInputs) then
                    local argb = join_argb(0, msgcolor[0] * 255, msgcolor[1] * 255, msgcolor[2] * 255)
                    settings.theme.message_color = argb; syncChatColorFromArgb(argb); save()
                end
            end
            imgui.Columns(1); imgui.EndChild()
        end
    else
        imgui.BeginChild('##AboutSysBlock', imgui.ImVec2(0, 0), true)
        CenterText(icon('MAXIMIZE') .. u8'Масштаб и управление скриптом'); imgui.Separator()
        imgui.Text(u8'Масштаб интерфейса (DPI):'); imgui.SameLine()
        imgui.PushItemWidth(180 * scale)
        imgui.SliderFloat('##slider_dpi', ui_dpi, 0.5, 2.5, '%.3f')
        imgui.PopItemWidth()
        if settings.cfg.custom_dpi ~= tonumber(string.format('%.3f', ui_dpi[0])) then
            imgui.SameLine()
            if imgui.SmallButton(icon('CIRCLE_ARROW_RIGHT') .. u8'Применить размер##apply_dpi') then
                imgui.OpenPopup(icon('TRIANGLE_EXCLAMATION') .. u8'Предупреждение##change_size')
            end
        end

        imgui.SetNextWindowPos(imgui.ImVec2(sizeX * 0.5, sizeY * 0.5), imgui.Cond.Always, imgui.ImVec2(0.5, 0.5))
        if imgui.BeginPopupModal(icon('TRIANGLE_EXCLAMATION') .. u8'Предупреждение##change_size', nil, imgui.WindowFlags.NoResize + imgui.WindowFlags.NoScrollbar + imgui.WindowFlags.AlwaysAutoResize) then
            CenterText(u8'Вы действительно хотите изменить размер интерфейса хелпера?')
            CenterText(u8('Текущий размер: ') .. tostring(settings.cfg.custom_dpi) .. u8(', выбранный новый: ') .. string.format('%.3f', ui_dpi[0]))
            local size_text = (settings.cfg.custom_dpi < ui_dpi[0]) and 'большой' or 'мелкий'
            imgui.TextColored(imgui.ImVec4(1, 0.3, 0.3, 1), u8('Если интерфейс станет слишком ') .. u8(size_text) .. u8(', используйте /fixsize'))
            imgui.Separator()
            if imgui.Button(icon('CIRCLE_XMARK') .. u8'Отмена##change_size', imgui.ImVec2(170 * scale, 28 * scale)) then
                ui_dpi[0] = settings.cfg.custom_dpi
                imgui.CloseCurrentPopup()
            end
            imgui.SameLine()
            if imgui.Button(icon('CIRCLE_ARROW_RIGHT') .. u8'Да, изменить##change_size', imgui.ImVec2(170 * scale, 28 * scale)) then
                local new_dpi = tonumber(string.format('%.3f', ui_dpi[0])) or 1.0
                settings.cfg.custom_dpi, settings.cfg.autofind_dpi = new_dpi, true; save()
                msg('Размер интерфейса изменён! Перезагрузка скрипта...'); imgui.CloseCurrentPopup(); restartScriptSoon(200)
            end
            imgui.EndPopup()
        end

        imgui.Spacing(); imgui.Separator(); imgui.Spacing()
        local sp = 7 * scale
        local w = (imgui.GetContentRegionAvail().x - sp * 2) / 3
        local h = 32 * scale
        if imgui.Button(icon('ROTATE_RIGHT') .. u8'Перезагрузить', imgui.ImVec2(w, h)) then restartScriptSoon(0) end
        imgui.SameLine(0, sp)
        if imgui.Button(icon('CLOUD_ARROW_DOWN') .. u8'Проверить обновления', imgui.ImVec2(w, h)) then msg('Проверка обновлений...'); check_update() end
        imgui.SameLine(0, sp)
        if imgui.Button(icon('POWER_OFF') .. u8'Отключить хелпер', imgui.ImVec2(w, h)) then imgui.OpenPopup('##confirm_unload') end

        imgui.Spacing()
        if imgui.Button(icon('ARROWS_ROTATE') .. u8'Сбросить позицию и размер окна хелпера', imgui.ImVec2(imgui.GetContentRegionAvail().x, 30 * scale)) then
            settings.windows_pos.mainmenu = { x = sizeX * 0.50, y = sizeY * 0.50 }
            settings.cfg.custom_dpi = calcDefaultDpi()
            settings.cfg.autofind_dpi = true
            ui_dpi[0] = settings.cfg.custom_dpi
            resetMainMenuPos = true
            save()
            msg('Позиция и размер окна хелпера сброшены до стандартных! Перезагрузка...'); restartScriptSoon(200)
        end

        imgui.SetNextWindowPos(imgui.ImVec2(sizeX * 0.5, sizeY * 0.5), imgui.Cond.Always, imgui.ImVec2(0.5, 0.5))
        if imgui.BeginPopupModal('##confirm_unload', nil, imgui.WindowFlags.AlwaysAutoResize + imgui.WindowFlags.NoTitleBar) then
            CenterText(u8'Вы действительно хотите выгрузить Truck Helper?'); imgui.Spacing()
            if imgui.Button(u8'Отмена', imgui.ImVec2(140 * scale, 30 * scale)) then imgui.CloseCurrentPopup() end
            imgui.SameLine()
            if imgui.Button(u8'Выгрузить', imgui.ImVec2(140 * scale, 30 * scale)) then reload_script = true; msg('Хелпер выгружен.'); thisScript():unload() end
            imgui.EndPopup()
        end
        imgui.EndChild()
    end
end

imgui.OnFrame(function() return InfoBarWin[0] end, function()
    imgui.SetNextWindowPos(imgui.ImVec2(settings.windows_pos.infobar.x, settings.windows_pos.infobar.y), imgui.Cond.FirstUseEver, imgui.ImVec2(0.5, 0.5))
    imgui.Begin('##TruckInfoBar', InfoBarWin, imgui.WindowFlags.NoResize + imgui.WindowFlags.NoTitleBar + imgui.WindowFlags.AlwaysAutoResize)

    local pos, sz = imgui.GetWindowPos(), imgui.GetWindowSize()
    settings.windows_pos.infobar.x, settings.windows_pos.infobar.y = pos.x + sz.x * 0.5, pos.y + sz.y * 0.5

    if settings.cfg.vremena then CenterText((timerRunning and icon('PLAY') or icon('PAUSE')) .. u8(format_clock(elapsedSeconds[0]))); imgui.Separator() end
    if settings.cfg.realtime then imgui.Text(icon('CLOCK') .. u8('Время: ') .. os.date('%H:%M:%S')) end
    if settings.cfg.zarplata then
        local m = settings.cfg.show_session_only and sessionStats.money or (settings.stats.zarplatas or 0)
        imgui.Text(icon('SACK_DOLLAR') .. u8('Доход') .. (settings.cfg.show_session_only and u8(' (смена): ') or u8(': ')) .. separator(m) .. '$')
    end
    if settings.cfg.larci then
        imgui.Text(icon('BOX') .. u8('Ларцов: ') .. tostring(settings.cfg.show_session_only and sessionStats.crates or (settings.stats.boxing or 0)) .. u8(' шт.'))
    end
    if settings.cfg.reisi then
        imgui.Text(icon('ROAD') .. u8('Рейсов: ') .. tostring(settings.cfg.show_session_only and sessionStats.trips or (settings.stats.reys or 0)))
    end
    if settings.cfg.innavigator then imgui.Text(icon('ROUTE') .. u8('Маршрут: ') .. u8(routeDirection)) end
    if settings.cfg.invzvesh then
        imgui.Text(icon('TRUCK_RAMP_BOX') .. u8('Весы: ')); imgui.SameLine(0, 0)
        imgui.TextColored(weightPassed and imgui.ImVec4(0.35, 0.90, 0.45, 1.0) or imgui.ImVec4(1.0, 0.45, 0.40, 1.0), u8(weightStatus))
    end
    imgui.End()
end)

local helpButtons = {
    { key = 'pochinka', ic = 'WRENCH', label = u8'Починить', cmd = '/repcar' },
    { key = 'fillcar', ic = 'GAS_PUMP', label = u8'Заправить', cmd = '/fillcar' },
    { key = 'key', ic = 'KEY', label = u8'Ключи', cmd = '/key' },
    { key = 'dveri', ic = 'DOOR_OPEN', label = u8'Двери', cmd = '/lock' },
    { key = 'rejim', ic = 'GAUGE_HIGH', label = u8'Режим', cmd = '/style' },
    { key = 'domk', ic = 'BLINDS_RAISED', label = u8'Домкрат', cmd = '/domkrat' },
    { key = 'lights', ic = 'LIGHTBULB', label = u8'Фары', cmd = '/lights' }
}

imgui.OnFrame(function() return HelpBarWin[0] end, function()
    local scale = uiScale()
    imgui.SetNextWindowPos(imgui.ImVec2(settings.windows_pos.helpbar.x, settings.windows_pos.helpbar.y), imgui.Cond.FirstUseEver, imgui.ImVec2(0.5, 0.5))
    imgui.PushStyleVarVec2(imgui.StyleVar.ItemSpacing, imgui.ImVec2(4 * scale, 3 * scale))
    imgui.PushStyleVarVec2(imgui.StyleVar.FramePadding, imgui.ImVec2(4 * scale, 2 * scale))
    imgui.Begin('##TruckHelpBar', HelpBarWin, imgui.WindowFlags.NoResize + imgui.WindowFlags.NoTitleBar + imgui.WindowFlags.AlwaysAutoResize + imgui.WindowFlags.NoBackground + imgui.WindowFlags.NoScrollbar)

    local pos, sz = imgui.GetWindowPos(), imgui.GetWindowSize()
    settings.windows_pos.helpbar.x, settings.windows_pos.helpbar.y = pos.x + sz.x * 0.5, pos.y + sz.y * 0.5

    local btnW = 100 * scale
    local btnH = 25 * scale
    for _, b in ipairs(helpButtons) do
        if settings.knopa[b.key] and imgui.Button(icon(b.ic) .. b.label, imgui.ImVec2(btnW, btnH)) then
            sampSendChat(b.cmd)
        end
    end
    imgui.End(); imgui.PopStyleVar(2)
end)

local tabRenderers = { RenderTab1, RenderTab2, RenderTab3, RenderTab4, RenderTab5 }

imgui.OnFrame(function() return MainMenu[0] end, function()
    local scale = uiScale()
    local winW = math.min(sizeX * 0.94, 720 * scale)
    local winH = math.min(sizeY * 0.90, 480 * scale)

    local menuCond = resetMainMenuPos and imgui.Cond.Always or imgui.Cond.FirstUseEver
    imgui.SetNextWindowPos(imgui.ImVec2(settings.windows_pos.mainmenu.x, settings.windows_pos.mainmenu.y), menuCond, imgui.ImVec2(0.5, 0.5))
    imgui.SetNextWindowSize(imgui.ImVec2(winW, winH), imgui.Cond.Always)
    resetMainMenuPos = false

    imgui.Begin(icon('TRUCK') .. u8'Truck Helper ' .. icon('TRUCK'), MainMenu, imgui.WindowFlags.NoCollapse + imgui.WindowFlags.NoResize)

    local mPos, mSz = imgui.GetWindowPos(), imgui.GetWindowSize()
    settings.windows_pos.mainmenu.x, settings.windows_pos.mainmenu.y = mPos.x + mSz.x * 0.5, mPos.y + mSz.y * 0.5

    local availW = imgui.GetContentRegionAvail().x
    local navBtnW = (availW - 28 * scale) / 5
    local navBtnH = 34 * scale
    local tabs = {
        { id = 1, label = icon('CHART_SIMPLE') .. u8'Рейс и HUD' },
        { id = 2, label = icon('BOOK') .. u8'Логи и БД' },
        { id = 3, label = icon('GAMEPAD') .. u8'Кнопки' },
        { id = 4, label = icon('SLIDERS') .. u8'Автоматика' },
        { id = 5, label = icon('CIRCLE_INFO') .. u8'О скрипте' }
    }
    for i, t in ipairs(tabs) do
        if i > 1 then imgui.SameLine() end
        local isSelected = (currentTab == t.id)
        if not isSelected then
            imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.16, 0.17, 0.20, 0.75))
        end
        if imgui.Button(t.label, imgui.ImVec2(navBtnW, navBtnH)) then currentTab = t.id end
        if not isSelected then
            imgui.PopStyleColor()
        end
    end
    imgui.Spacing()

    if tabRenderers[currentTab] then tabRenderers[currentTab]() end

    imgui.End()
end)

imgui.OnFrame(function() return FoundUpdateWin[0] end, function()
    local scale = uiScale()
    imgui.SetNextWindowPos(imgui.ImVec2(sizeX * 0.5, sizeY * 0.5), imgui.Cond.FirstUseEver, imgui.ImVec2(0.5, 0.5))
    imgui.Begin(icon('CIRCLE_INFO') .. u8'Доступно обновление##update', FoundUpdateWin, imgui.WindowFlags.NoCollapse + imgui.WindowFlags.NoResize + imgui.WindowFlags.AlwaysAutoResize)
    CenterText(u8'Установлена версия: ' .. tostring(thisScript().version) .. '  |  Новая версия: ' .. updateVer)
    imgui.Separator(); imgui.Text(u8(updateInfoText)); imgui.Separator()
    if imgui.Button(icon('CIRCLE_XMARK') .. u8'Позже', imgui.ImVec2(180 * scale, 32 * scale)) then FoundUpdateWin[0] = false end
    imgui.SameLine()
    if imgui.Button(icon('DOWNLOAD') .. u8'Обновить сейчас', imgui.ImVec2(180 * scale, 32 * scale)) then
        download_helper = true; downloadFileFromUrlToPath(updateUrl, pathHelper); FoundUpdateWin[0] = false
    end
    imgui.End()
end)

function main()
    if not isSampfuncsLoaded() or not isSampLoaded() then return end
    while not isSampAvailable() do wait(100) end
    while not sampIsLocalPlayerSpawned() do wait(100) end

    sampRegisterChatCommand('db', function() MainMenu[0] = not MainMenu[0] end)
    sampRegisterChatCommand('fixsize', function()
        settings.cfg.custom_dpi = calcDefaultDpi()
        settings.cfg.autofind_dpi = true
        ui_dpi[0] = settings.cfg.custom_dpi
        save()
        msg('Размер интерфейса сброшен до стандартного! Перезагрузка...'); restartScriptSoon(200)
    end)
    sampRegisterChatCommand('calc', function(arg)
        if not arg or #arg == 0 then return msg('Использование: ' .. themeCache.hex .. '/calc [пример] {FFFFFF}(например: /calc 450000 * 5)') end
        local res = safeEvalMath(arg)
        if res then msg(arg .. ' = ' .. themeCache.hex .. separator(res) .. (res % 1 ~= 0 and string.format(' (%.2f)', res) or ''))
        else msg('{FF5252}Некорректное математическое выражение!') end
    end)

    lua_thread.create(function()
        while true do
            wait(1000)
            if timerRunning then
                elapsedSeconds[0], shiftSeconds = elapsedSeconds[0] + 1, shiftSeconds + 1
                settings.cfg.time = elapsedSeconds[0]
                if (os.clock() - lastSaveClock) >= 15 then save(); lastSaveClock = os.clock() end
            elseif onActiveShift then
                shiftSeconds = shiftSeconds + 1
            end
            if dbDirty and (os.clock() - lastDbSaveClock) >= 2.0 then save_history_db(true) end
        end
    end)

    lua_thread.create(function()
        local wasInCar = false
        while true do
            wait(100)
            local inCar = isCharInAnyCar(PLAYER_PED)
            if inCar and not wasInCar and settings.cfg.auto_engine_lights then
                local car = storeCarCharIsInNoSave(PLAYER_PED)
                if getDriverOfCar(car) == PLAYER_PED then
                    wait(400)
                    if not isCarEngineOn(car) then sampSendChat('/engine') end
                    wait(300)
                    sampSendChat('/lights')
                end
            end
            wasInCar = inCar
        end
    end)

    msg('Загрузка успешно завершена! Открыть меню: ' .. themeCache.hex .. '/db')
    check_update()
    wait(-1)
end

function onScriptTerminate(script, game_quit)
    if script == thisScript() then
        flushCompletedTrip(); save(); save_history_db(true)
        if not game_quit and not reload_script then print('[Truck Helper] Скрипт был неожиданно остановлен.') end
    end
end