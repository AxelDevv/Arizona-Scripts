script_name("Truck Helper")
script_author("AxelDevv")
script_version("3.3")

require('lib.moonloader')
local encoding = require('encoding')
encoding.default = 'CP1251'
local u8 = encoding.UTF8

local ffi = require('ffi')
local imgui = require('mimgui')
local new = imgui.new
local sampev = require('samp.events')

local fa_ok, fa = pcall(require, 'fAwesome6_solid')
if not fa_ok then
    fa_ok, fa = pcall(require, 'fAwesome6')
end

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

local weekdayNames = {
    [1] = 'Понедельник',
    [2] = 'Вторник',
    [3] = 'Среда',
    [4] = 'Четверг',
    [5] = 'Пятница',
    [6] = 'Суббота',
    [7] = 'Воскресенье'
}

local weekdayShort = {
    [1] = 'Пн',
    [2] = 'Вт',
    [3] = 'Ср',
    [4] = 'Чт',
    [5] = 'Пт',
    [6] = 'Сб',
    [7] = 'Вс'
}

local function getRuWeekdayIndex(ts)
    local w = tonumber(os.date('%w', ts)) or 0
    return (w == 0) and 7 or w
end

local default_settings = {
    cfg = {
        time = 0,
        vremena = true,
        innavigator = true,
        skipdialogi = true,
        invzvesh = true,
        zarplata = true,
        zarplata_hour = true,
        larci = true,
        reisi = true,
        realtime = true,
        show_infobar = true,
        show_helpbar = true,
        show_session_only = false,
        auto_engine_lights = false,
        cruise_speed = 90,
        custom_dpi = DPI,
        autofind_dpi = false,
        transparent = 85
    },
    stats = {
        boxing = 0,
        zarplatas = 0,
        reys = 0,
        crates_detail = {}
    },
    theme = {
        mode = 0,
        moonmonet = 40703,
        message_color = 40703
    },
    knopa = {
        pochinka = true,
        fillcar = true,
        dveri = true,
        key = true,
        rejim = true,
        domk = true,
        lights = true,
        cruise = true
    },
    windows_pos = {
        infobar = { x = sizeX * 0.82, y = sizeY * 0.35 },
        helpbar = { x = sizeX * 0.88, y = sizeY * 0.65 },
        mainmenu = { x = sizeX * 0.50, y = sizeY * 0.50 }
    }
}

local default_weekdays_db = {
    ['1'] = { money = 0, trips = 0, crates = 0 },
    ['2'] = { money = 0, trips = 0, crates = 0 },
    ['3'] = { money = 0, trips = 0, crates = 0 },
    ['4'] = { money = 0, trips = 0, crates = 0 },
    ['5'] = { money = 0, trips = 0, crates = 0 },
    ['6'] = { money = 0, trips = 0, crates = 0 },
    ['7'] = { money = 0, trips = 0, crates = 0 }
}

local settings = {}
local historyDB = {
    logs = {},
    weekdays = {}
}
local tripsDB = {}
local cratesDB = {}

local function ensureDbFolder()
    if not doesDirectoryExist(configDir) then
        createDirectory(configDir)
    end
    if not doesDirectoryExist(dbDir) then
        createDirectory(dbDir)
    end
end

local function safeEncodeJson(tbl)
    if dkjson_ok then
        local ok, res = pcall(dkjson.encode, tbl, { indent = true })
        if ok and res then return res end
    end
    local ok, res = pcall(encodeJson, tbl)
    return ok and res or nil
end

local function writeJsonDb(filePath, dataTbl)
    ensureDbFolder()
    local encoded = safeEncodeJson(dataTbl)
    if not encoded then return false end
    local f, err = io.open(filePath, 'w')
    if f then
        f:write(encoded)
        f:close()
        return true
    else
        print('[Truck Helper] Ошибка записи БД (' .. tostring(filePath) .. '): ' .. tostring(err))
        return false
    end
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
            if type(target[k]) ~= 'table' then
                target[k] = {}
                changed = true
            end
            if mergeDefaults(v, target[k]) then
                changed = true
            end
        elseif target[k] == nil then
            target[k] = v
            changed = true
        end
    end
    return changed
end

function save()
    return writeJsonDb(pathSettings, settings)
end

function save_history_db()
    while #historyDB.logs > 500 do
        table.remove(historyDB.logs)
    end
    while #tripsDB > 500 do
        table.remove(tripsDB)
    end
    while #cratesDB > 500 do
        table.remove(cratesDB)
    end
    local ok1 = writeJsonDb(pathLogs, historyDB.logs)
    local ok2 = writeJsonDb(pathWeekdays, historyDB.weekdays)
    local ok3 = writeJsonDb(pathTrips, tripsDB)
    local ok4 = writeJsonDb(pathCrates, cratesDB)
    return ok1 and ok2 and ok3 and ok4
end

function load_settings()
    ensureDbFolder()
    local parsed = readJsonDb(pathSettings)
    if parsed then
        settings = parsed
        local changed = mergeDefaults(default_settings, settings)
        if settings.theme and settings.theme.moonmonet == 61951 then
            settings.theme.moonmonet = 40703
            settings.theme.message_color = 40703
            changed = true
        end
        if changed then
            save()
        end
    else
        settings = default_settings
        save()
    end
end

function load_history_db()
    ensureDbFolder()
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

    save_history_db()
end

load_settings()
load_history_db()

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

if not monet_ok and settings.theme.mode == 0 then
    settings.theme.mode = 1
    save()
end

local currentTab = 1
local reload_script = false
local need_update_helper = false
local download_helper = false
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
local ui_zarplata_hour = new.bool(settings.cfg.zarplata_hour)
local ui_larci = new.bool(settings.cfg.larci)
local ui_reisi = new.bool(settings.cfg.reisi)
local ui_innavigator = new.bool(settings.cfg.innavigator)
local ui_invzvesh = new.bool(settings.cfg.invzvesh)
local ui_skipdialogi = new.bool(settings.cfg.skipdialogi)
local ui_session_only = new.bool(settings.cfg.show_session_only)
local ui_auto_engine = new.bool(settings.cfg.auto_engine_lights)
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
local ui_btn_cruise = new.bool(settings.knopa.cruise)

local logFilterType = 1
local logSearchBuf = new.char[64]('')

local sessionStats = {
    money = 0,
    crates = 0,
    trips = 0,
    crates_detail = {}
}

local currentTripBuffer = {
    active = false,
    route = 'Не определён',
    baseSalary = 0,
    bonusSalary = 0,
    crates = {}
}

local weightStatus = 'Не пройдено'
local weightPassed = false
local routeDirection = 'Ожидание рейса'
local onActiveShift = false
local timerRunning = false
local elapsedSeconds = new.int(settings.cfg.time or 0)
local CruiseControl = {
    active = false,
    wait_point = false,
    point = { x = 0, y = 0, z = 0 }
}
local lastSaveClock = os.clock()

local themeCache = {
    hex = '{009EFF}',
    u32 = 40703,
    accentVec4 = imgui.ImVec4(0.0, 0.62, 1.0, 1.0)
}
local mmcolor = new.float[3](0.0, 0.62, 1.0)
local msgcolor = new.float[3](0.0, 0.62, 1.0)

local function icon(name)
    if fa_ok and fa and fa[name] then
        return fa[name] .. ' '
    end
    return ''
end

local function explode_argb(argb)
    local a = bit.band(bit.rshift(argb, 24), 0xFF)
    local r = bit.band(bit.rshift(argb, 16), 0xFF)
    local g = bit.band(bit.rshift(argb, 8), 0xFF)
    local b = bit.band(argb, 0xFF)
    return a, r, g, b
end

local function join_argb(a, r, g, b)
    local argb = b
    argb = bit.bor(argb, bit.lshift(g, 8))
    argb = bit.bor(argb, bit.lshift(r, 16))
    argb = bit.bor(argb, bit.lshift(a, 24))
    return argb
end

local function argbToHexWithoutAlpha(r, g, b)
    return string.format('%02X%02X%02X', math.floor(r), math.floor(g), math.floor(b))
end

local function color_to_float3(color)
    local _, r, g, b = explode_argb(color)
    return r / 255, g / 255, b / 255
end

local function syncChatColorFromArgb(argb)
    local _, r, g, b = explode_argb(argb)
    local hex = argbToHexWithoutAlpha(r, g, b)
    themeCache.hex = '{' .. hex .. '}'
    themeCache.u32 = join_argb(0, r, g, b)
end

local function ColorAccentsAdapter(color)
    local a, r, g, b = explode_argb(color)
    local obj = { a = a, r = r, g = g, b = b }
    function obj:apply_alpha(alpha)
        self.a = alpha
        return self
    end
    function obj:as_vec4()
        return imgui.ImVec4(self.r / 255, self.g / 255, self.b / 255, self.a / 255)
    end
    return obj
end

local function stripColors(str)
    return (str:gsub('{%x%x%x%x%x%x}', ''))
end

local function parseMoney(rawStr)
    if not rawStr then return 0 end
    local digits = rawStr:gsub('[^%d]', '')
    return tonumber(digits) or 0
end

function separator(number)
    local formatted = tostring(math.floor(tonumber(number) or 0)):reverse():gsub('%d%d%d', '%1 '):reverse()
    return (formatted:gsub('^%s+', ''))
end

local function addLogEntry(entryType, summaryText, moneyAmount, routeName, itemsText)
    local now = os.time()
    local timeStr = os.date('%H:%M:%S', now)
    local dateStr = os.date('%d.%m.%Y', now)
    local wdIdx = getRuWeekdayIndex(now)

    local entry = {
        ts = now,
        date = dateStr,
        time = timeStr,
        weekday = wdIdx,
        type = entryType,
        text = summaryText,
        money = moneyAmount or 0,
        route = routeName or '',
        items = itemsText or ''
    }

    table.insert(historyDB.logs, 1, entry)
    if entryType == 'trip' then
        table.insert(tripsDB, 1, entry)
    elseif entryType == 'crate' then
        table.insert(cratesDB, 1, entry)
    end
    save_history_db()
end

local function recordWeekdayStats(moneyDelta, tripsDelta, cratesDelta)
    local wdKey = tostring(getRuWeekdayIndex(os.time()))
    if not historyDB.weekdays[wdKey] then
        historyDB.weekdays[wdKey] = { money = 0, trips = 0, crates = 0 }
    end
    local wd = historyDB.weekdays[wdKey]
    wd.money = (wd.money or 0) + (moneyDelta or 0)
    wd.trips = (wd.trips or 0) + (tripsDelta or 0)
    wd.crates = (wd.crates or 0) + (cratesDelta or 0)
    save_history_db()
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

    if not settings.stats.crates_detail then settings.stats.crates_detail = {} end
    settings.stats.crates_detail[crateName] = (settings.stats.crates_detail[crateName] or 0) + count
    sessionStats.crates_detail[crateName] = (sessionStats.crates_detail[crateName] or 0) + count

    recordWeekdayStats(0, 0, count)
end

local function flushCompletedTrip()
    if not currentTripBuffer.active then return end
    local totalTripMoney = currentTripBuffer.baseSalary + currentTripBuffer.bonusSalary
    local routeStr = (currentTripBuffer.route and currentTripBuffer.route ~= '' and currentTripBuffer.route ~= 'Ожидание рейса')
        and currentTripBuffer.route or 'Маршрут не указан'

    local lootList = {}
    for cName, cQty in pairs(currentTripBuffer.crates) do
        table.insert(lootList, cName .. ' (x' .. cQty .. ')')
    end
    local lootStr = (#lootList > 0) and table.concat(lootList, ', ') or 'Без ларцов'

    local summary = string.format(
        'Рейс завершён [%s] | Зарплата: $%s%s | Лут: %s',
        routeStr,
        separator(totalTripMoney),
        currentTripBuffer.bonusSalary > 0 and (' (в т.ч. бонус $' .. separator(currentTripBuffer.bonusSalary) .. ')') or '',
        lootStr
    )

    addLogEntry('trip', summary, totalTripMoney, routeStr, lootStr)

    currentTripBuffer.active = false
    currentTripBuffer.baseSalary = 0
    currentTripBuffer.bonusSalary = 0
    currentTripBuffer.crates = {}
end

local function apply_base_style()
    local scale = settings.cfg.custom_dpi or 1.0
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
    local colors = imgui.GetStyle().Colors
    local clr = imgui.Col

    syncChatColorFromArgb(settings.theme.message_color or 40703)
    themeCache.accentVec4 = imgui.ImVec4(0.35, 0.72, 1.00, 1.00)

    colors[clr.Text] = imgui.ImVec4(1.00, 1.00, 1.00, 1.00)
    colors[clr.TextDisabled] = imgui.ImVec4(0.50, 0.50, 0.50, 1.00)
    colors[clr.WindowBg] = imgui.ImVec4(0.07, 0.07, 0.07, alpha)
    colors[clr.ChildBg] = imgui.ImVec4(0.09, 0.09, 0.10, alpha)
    colors[clr.PopupBg] = imgui.ImVec4(0.08, 0.08, 0.09, 0.96)
    colors[clr.Border] = imgui.ImVec4(0.25, 0.25, 0.27, alpha)
    colors[clr.BorderShadow] = imgui.ImVec4(0.00, 0.00, 0.00, 0.00)
    colors[clr.Separator] = imgui.ImVec4(0.25, 0.25, 0.27, alpha)
    colors[clr.FrameBg] = imgui.ImVec4(0.14, 0.14, 0.15, alpha)
    colors[clr.FrameBgHovered] = imgui.ImVec4(0.24, 0.24, 0.26, alpha)
    colors[clr.FrameBgActive] = imgui.ImVec4(0.28, 0.28, 0.30, alpha)
    colors[clr.TitleBg] = imgui.ImVec4(0.10, 0.10, 0.11, alpha)
    colors[clr.TitleBgActive] = imgui.ImVec4(0.13, 0.13, 0.14, alpha)
    colors[clr.TitleBgCollapsed] = imgui.ImVec4(0.10, 0.10, 0.11, alpha)
    colors[clr.MenuBarBg] = imgui.ImVec4(0.12, 0.12, 0.12, alpha)
    colors[clr.ScrollbarBg] = imgui.ImVec4(0.05, 0.05, 0.05, 0.00)
    colors[clr.ScrollbarGrab] = imgui.ImVec4(0.28, 0.28, 0.30, alpha)
    colors[clr.ScrollbarGrabHovered] = imgui.ImVec4(0.41, 0.41, 0.43, alpha)
    colors[clr.ScrollbarGrabActive] = imgui.ImVec4(0.51, 0.51, 0.53, alpha)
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
    local colors = imgui.GetStyle().Colors
    local clr = imgui.Col

    syncChatColorFromArgb(settings.theme.message_color or 40703)
    themeCache.accentVec4 = imgui.ImVec4(0.05, 0.42, 0.82, 1.00)

    colors[clr.Text] = imgui.ImVec4(0.06, 0.06, 0.08, 1.00)
    colors[clr.TextDisabled] = imgui.ImVec4(0.45, 0.45, 0.48, 1.00)
    colors[clr.WindowBg] = imgui.ImVec4(0.94, 0.94, 0.95, alpha)
    colors[clr.ChildBg] = imgui.ImVec4(0.90, 0.90, 0.92, alpha)
    colors[clr.PopupBg] = imgui.ImVec4(0.95, 0.95, 0.96, 0.98)
    colors[clr.Border] = imgui.ImVec4(0.65, 0.65, 0.70, alpha)
    colors[clr.BorderShadow] = imgui.ImVec4(0.00, 0.00, 0.00, 0.00)
    colors[clr.Separator] = imgui.ImVec4(0.70, 0.70, 0.75, alpha)
    colors[clr.FrameBg] = imgui.ImVec4(0.84, 0.85, 0.88, alpha)
    colors[clr.FrameBgHovered] = imgui.ImVec4(0.78, 0.84, 0.92, alpha)
    colors[clr.FrameBgActive] = imgui.ImVec4(0.70, 0.80, 0.92, alpha)
    colors[clr.TitleBg] = imgui.ImVec4(0.86, 0.87, 0.89, alpha)
    colors[clr.TitleBgActive] = imgui.ImVec4(0.82, 0.84, 0.88, alpha)
    colors[clr.TitleBgCollapsed] = imgui.ImVec4(0.86, 0.87, 0.89, alpha)
    colors[clr.MenuBarBg] = imgui.ImVec4(0.88, 0.88, 0.90, alpha)
    colors[clr.ScrollbarBg] = imgui.ImVec4(0.02, 0.02, 0.02, 0.00)
    colors[clr.ScrollbarGrab] = imgui.ImVec4(0.55, 0.55, 0.60, alpha)
    colors[clr.ScrollbarGrabHovered] = imgui.ImVec4(0.45, 0.45, 0.50, alpha)
    colors[clr.ScrollbarGrabActive] = imgui.ImVec4(0.35, 0.35, 0.40, alpha)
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
    if mode == 1 then
        apply_dark_theme()
        return
    elseif mode == 2 then
        apply_white_theme()
        return
    end

    apply_base_style()
    local alphaMult = (settings.cfg.transparent or 85) / 100
    local colors = imgui.GetStyle().Colors
    local clr = imgui.Col

    if monet_ok and monet then
        local gen = monet.buildColors(settings.theme.moonmonet, 1.0, true)
        syncChatColorFromArgb(settings.theme.moonmonet)
        themeCache.accentVec4 = ColorAccentsAdapter(gen.accent1.color_300):as_vec4()

        colors[clr.Text] = ColorAccentsAdapter(gen.accent2.color_50):as_vec4()
        colors[clr.TextDisabled] = ColorAccentsAdapter(gen.neutral1.color_500):as_vec4()
        colors[clr.WindowBg] = ColorAccentsAdapter(gen.neutral1.color_900):apply_alpha(math.floor(245 * alphaMult)):as_vec4()
        colors[clr.ChildBg] = ColorAccentsAdapter(gen.neutral1.color_800):apply_alpha(math.floor(210 * alphaMult)):as_vec4()
        colors[clr.PopupBg] = ColorAccentsAdapter(gen.neutral1.color_800):apply_alpha(248):as_vec4()
        colors[clr.Border] = ColorAccentsAdapter(gen.accent1.color_300):apply_alpha(95):as_vec4()
        colors[clr.BorderShadow] = imgui.ImVec4(0.00, 0.00, 0.00, 0.00)
        colors[clr.Separator] = ColorAccentsAdapter(gen.accent1.color_300):apply_alpha(75):as_vec4()
        colors[clr.FrameBg] = ColorAccentsAdapter(gen.accent2.color_700):apply_alpha(150):as_vec4()
        colors[clr.FrameBgHovered] = ColorAccentsAdapter(gen.accent2.color_600):apply_alpha(190):as_vec4()
        colors[clr.FrameBgActive] = ColorAccentsAdapter(gen.accent1.color_600):apply_alpha(210):as_vec4()
        colors[clr.TitleBg] = ColorAccentsAdapter(gen.neutral1.color_900):as_vec4()
        colors[clr.TitleBgActive] = ColorAccentsAdapter(gen.accent2.color_800):as_vec4()
        colors[clr.TitleBgCollapsed] = ColorAccentsAdapter(gen.neutral1.color_900):apply_alpha(180):as_vec4()
        colors[clr.CheckMark] = ColorAccentsAdapter(gen.accent1.color_300):as_vec4()
        colors[clr.SliderGrab] = ColorAccentsAdapter(gen.accent1.color_400):as_vec4()
        colors[clr.SliderGrabActive] = ColorAccentsAdapter(gen.accent1.color_200):as_vec4()
        colors[clr.Button] = ColorAccentsAdapter(gen.accent1.color_600):apply_alpha(215):as_vec4()
        colors[clr.ButtonHovered] = ColorAccentsAdapter(gen.accent1.color_500):as_vec4()
        colors[clr.ButtonActive] = ColorAccentsAdapter(gen.accent1.color_400):as_vec4()
        colors[clr.Header] = ColorAccentsAdapter(gen.accent1.color_600):apply_alpha(180):as_vec4()
        colors[clr.HeaderHovered] = ColorAccentsAdapter(gen.accent1.color_500):as_vec4()
        colors[clr.HeaderActive] = ColorAccentsAdapter(gen.accent1.color_400):as_vec4()
        colors[clr.ScrollbarBg] = imgui.ImVec4(0, 0, 0, 0)
        colors[clr.ScrollbarGrab] = ColorAccentsAdapter(gen.accent1.color_500):apply_alpha(140):as_vec4()
        colors[clr.ScrollbarGrabHovered] = ColorAccentsAdapter(gen.accent1.color_400):as_vec4()
        colors[clr.ScrollbarGrabActive] = ColorAccentsAdapter(gen.accent1.color_300):as_vec4()
    else
        apply_dark_theme()
    end
end

function msg(text)
    sampAddChatMessage(themeCache.hex .. '[Truck Helper]: {FFFFFF}' .. text, themeCache.u32)
end

function show_arz_notify(ntype, title, text, duration)
    if IS_MOBILE then
        local styleInt = 3
        if ntype == 'success' then styleInt = 1
        elseif ntype == 'error' then styleInt = 2 end

        local bs1 = raknetNewBitStream()
        raknetBitStreamWriteInt8(bs1, 62)
        raknetBitStreamWriteInt8(bs1, 6)
        raknetBitStreamWriteBool(bs1, true)
        raknetEmulPacketReceiveBitStream(220, bs1)
        raknetDeleteBitStream(bs1)

        local jsonStr = encodeJson({
            styleInt = styleInt,
            title = title,
            text = text,
            duration = duration or 2500
        })
        local bs2 = raknetNewBitStream()
        raknetBitStreamWriteInt8(bs2, 84)
        raknetBitStreamWriteInt8(bs2, 6)
        raknetBitStreamWriteInt8(bs2, 0)
        raknetBitStreamWriteInt32(bs2, #jsonStr)
        raknetBitStreamWriteString(bs2, jsonStr)
        raknetEmulPacketReceiveBitStream(220, bs2)
        raknetDeleteBitStream(bs2)
    else
        local str = ("window.executeEvent('event.notify.initialize', '[\"%s\", \"%s\", \"%s\", \"%s\"]');"):format(ntype, title, text, duration or 2500)
        local bs = raknetNewBitStream()
        raknetBitStreamWriteInt8(bs, 17)
        raknetBitStreamWriteInt32(bs, 0)
        raknetBitStreamWriteInt32(bs, #str)
        raknetBitStreamWriteString(bs, str)
        raknetEmulPacketReceiveBitStream(220, bs)
        raknetDeleteBitStream(bs)
    end
end

function format_clock(sec)
    sec = tonumber(sec) or 0
    local days = math.floor(sec / 86400)
    local hours = math.floor((sec % 86400) / 3600)
    local mins = math.floor((sec % 3600) / 60)
    local s = sec % 60
    if days > 0 then
        return string.format('%dд %02d:%02d:%02d', days, hours, mins, s)
    end
    return string.format('%02d:%02d:%02d', hours, mins, s)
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
    if #clean == 0 or clean:find('[^%d%+%-%*%/%%%.%(%)]') then
        return nil
    end
    local fn = load('return (' .. clean .. ')', 'calc', 't', {})
    if not fn then return nil end
    local ok, res = pcall(fn)
    if ok and type(res) == 'number' and res == res and math.abs(res) ~= math.huge then
        return res
    end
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
        local r, c, h = http.request({ method = 'HEAD', url = u })
        if c ~= 200 then return false, c end
        local total_size = h and h['content-length'] or 0
        local f = io.open(p, 'wb')
        if not f then return false, 'failed to open file' end
        local lastProg = 0
        local success, res, status_code = pcall(http.request, {
            method = 'GET',
            url = u,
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
        if not res then return false, status_code end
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
        local st = thread:status()
        if st == 'completed' then
            local ok, val = thread:get()
            if ok then callback('finished', val) else callback('error', val) end
        else
            callback('error', 'thread failed')
        end
    end)
end

local function readJsonFile(filePath)
    if not doesFileExist(filePath) then return nil end
    local f = io.open(filePath, 'r')
    if not f then return nil end
    local content = f:read('*a')
    f:close()
    local ok, data = pcall(decodeJson, content)
    return (ok and type(data) == 'table') and data or nil
end

function check_update()
    local path = configDir .. '/Update_Info.json'
    os.remove(path)
    local url = 'https://github.com/LikuurM/Arizona-Scripts/raw/refs/heads/main/Update_Info.json'
    if IS_MOBILE and effil_ok then
        downloadToFile(url, path, function(status)
            if status == 'finished' then
                local info = readJsonFile(path)
                if info and info.current_version and tostring(thisScript().version) ~= tostring(info.current_version) then
                    need_update_helper = true
                    updateUrl = info.update_url or ''
                    updateVer = tostring(info.current_version)
                    updateInfoText = tostring(info.update_info or 'Улучшения и исправления ошибок.')
                    FoundUpdateWin[0] = true
                    msg('Доступно обновление до версии ' .. themeCache.hex .. updateVer)
                end
            end
        end)
    elseif not IS_MOBILE then
        downloadUrlToFile(url, path, function(_, status)
            if status == 6 then
                local info = readJsonFile(path)
                if info and info.current_version and tostring(thisScript().version) ~= tostring(info.current_version) then
                    need_update_helper = true
                    updateUrl = info.update_url or ''
                    updateVer = tostring(info.current_version)
                    updateInfoText = tostring(info.update_info or '')
                    FoundUpdateWin[0] = true
                end
            end
        end)
    end
end

function downloadFileFromUrlToPath(url, path)
    if IS_MOBILE and effil_ok then
        downloadToFile(url, path, function(status)
            if status == 'finished' and download_helper then
                msg('Обновление загружено! Перезагрузка скрипта...')
                reload_script = true
                lua_thread.create(function()
                    wait(300)
                    thisScript():reload()
                end)
            elseif status == 'error' then
                msg('Ошибка при скачивании обновления.')
            end
        end)
    elseif not IS_MOBILE then
        downloadUrlToFile(url, path, function(_, status)
            if status == 6 and download_helper then
                reload_script = true
                thisScript():reload()
            end
        end)
    end
end

local navigatorRoutes = {
    x = {
        { 1484, 'Лас-Вентурас — Диллимор' },
        { 1476, 'Лас-Вентурас — Ангел-Пайн' },
        { 2166, 'Лос-Сантос — Ангел-Пайн' },
        { 2227, 'Лос-Сантос — Лас-Пайсадас' }
    },
    y = {
        { 304, 'Сан-Фиерро — Лас-Пайсадас' },
        { 233, 'Сан-Фиерро — Диллимор' }
    }
}

local knownCrates = {
    ['Ларец дальнобойщика'] = true,
    ['Ларец с премией'] = true,
    ['Super Car Box'] = true,
    ['Ларец олигарха'] = true,
    ['Ларец организации'] = true,
    ['Rare Box Yellow'] = true,
    ['Rare Box Red'] = true,
    ['Rare Box Blue'] = true,
    ['Концепткар ларец'] = true,
    ['Ларец кладоискателя'] = true
}

function sampev.onSetRaceCheckpoint(ctype, position, nextPosition, size)
    local px = math.floor(position.x)
    local py = math.floor(position.y)
    for _, item in ipairs(navigatorRoutes.x) do
        if math.abs(px - item[1]) <= 3 then
            routeDirection = item[2]
            onActiveShift = true
            return
        end
    end
    for _, item in ipairs(navigatorRoutes.y) do
        if math.abs(py - item[1]) <= 3 then
            routeDirection = item[2]
            onActiveShift = true
            return
        end
    end
end

function sampev.onServerMessage(color, text)
    local cleanText = stripColors(text)

    if cleanText:find('^%[.-%]%s*.-%[%d+%]:') or cleanText:find('^[A-Za-z0-9_]+%[%d+%]:') or cleanText:find('говорит:') then
        return
    end

    if cleanText:find('Вы успешно взяли груз') or cleanText:find('Доставьте груз') or cleanText:find('взвешивание') then
        onActiveShift = true
    end

    if cleanText:find('Взвешивание завершено') then
        weightStatus = 'Пройдено'
        weightPassed = true
        onActiveShift = true
        show_arz_notify('success', 'Truck Helper', 'Взвешивание успешно пройдено!', 2000)
        addLogEntry('event', 'Пройдено взвешивание груза', 0, routeDirection, '')
    end

    local itemName, itemQty = cleanText:match("Вам [бБ]ыл добавлен предмет '([^']+)'%s*%(x(%d+)%)")
    if not itemName then
        itemName = cleanText:match("Вам [бБ]ыл добавлен предмет '([^']+)'")
        itemQty = 1
    end
    if not itemName then
        itemName, itemQty = cleanText:match("Вам добавлен предмет '([^']+)'%s*%(x(%d+)%)")
    end
    if not itemName then
        itemName = cleanText:match("Вам добавлен предмет '([^']+)'")
        itemQty = 1
    end

    if itemName then
        local qty = tonumber(itemQty) or 1
        local isTruckerCrate = (itemName == 'Ларец дальнобойщика')
        local isKnownCrate = knownCrates[itemName] or itemName:find('Ларец') or itemName:find('Box')

        if isTruckerCrate or (onActiveShift and isKnownCrate) then
            addCrateStat(itemName, qty)
            save()
            show_arz_notify('success', 'Выпал ларец!', itemName .. ' (+' .. qty .. ' шт.) | Всего: ' .. sessionStats.crates, 2800)

            if currentTripBuffer.active then
                currentTripBuffer.crates[itemName] = (currentTripBuffer.crates[itemName] or 0) + qty
            else
                addLogEntry('crate', 'Выпал предмет: ' .. itemName .. ' (x' .. qty .. ')', 0, routeDirection, itemName .. ' (x' .. qty .. ')')
            end
        end
    end

    local rawSalary = cleanText:match('Ваша зарплата за рейс:%s*%$([%d%.,%s]+)')
    if rawSalary then
        if currentTripBuffer.active then
            flushCompletedTrip()
        end

        local num = parseMoney(rawSalary)
        addMoneyStat(num)
        settings.stats.reys = (settings.stats.reys or 0) + 1
        sessionStats.trips = sessionStats.trips + 1
        recordWeekdayStats(0, 1, 0)

        currentTripBuffer.active = true
        currentTripBuffer.route = routeDirection
        currentTripBuffer.baseSalary = num
        currentTripBuffer.bonusSalary = 0
        currentTripBuffer.crates = {}

        lua_thread.create(function()
            wait(1500)
            flushCompletedTrip()
        end)

        weightStatus = 'Не пройдено'
        weightPassed = false
        routeDirection = 'Рейс завершён'
        save()
        show_arz_notify('info', 'Рейс #' .. sessionStats.trips .. ' завершён', 'Заработано: $' .. separator(num), 2800)
    end

    local rawFam = cleanText:match('Благодаря улучшениям вашей семьи вы получаете дополнительную зарплату:%s*%$([%d%.,%s]+)')
    if rawFam then
        local num = parseMoney(rawFam)
        addMoneyStat(num)
        save()
        if currentTripBuffer.active then
            currentTripBuffer.bonusSalary = currentTripBuffer.bonusSalary + num
        else
            addLogEntry('bonus', 'Семейный бонус к зарплате: +$' .. separator(num), num, routeDirection, '')
        end
    end

    local rawBonus = cleanText:match('Дополнительная премия за рейс:%s*%$([%d%.,%s]+)')
        or cleanText:match('Бонус за навык дальнобойщика:%s*%$([%d%.,%s]+)')
        or cleanText:match('Вы получили премию:%s*%$([%d%.,%s]+)')
    if rawBonus then
        local num = parseMoney(rawBonus)
        addMoneyStat(num)
        save()
        if currentTripBuffer.active then
            currentTripBuffer.bonusSalary = currentTripBuffer.bonusSalary + num
        else
            addLogEntry('bonus', 'Дополнительная премия за рейс: +$' .. separator(num), num, routeDirection, '')
        end
    end

    if cleanText:find('Вы закончили рабочий день') or cleanText:find('Рабочий день завершён') then
        flushCompletedTrip()
        onActiveShift = false
        routeDirection = 'Смена окончена'
        weightStatus = 'Не пройдено'
        weightPassed = false
        addLogEntry('event', 'Рабочий день дальнобойщика завершён', 0, '', '')
    end
end

function sampev.onShowDialog(id, style, title, button1, button2, text)
    if settings.cfg.skipdialogi and (id == 15558 or id == 15508) then
        if arz_ok and arz and arz.sampCloseCurrentDialogWithButton then
            pcall(arz.sampCloseCurrentDialogWithButton, 1)
        else
            sampSendDialogResponse(id, 1, -1, '')
        end
        return false
    end
end

function sampev.onShowTextDraw(id, data)
    if data and data.text then
        if data.text:find('Style: ~r~Sport!') then
            msg('Режим езды: {FF5252}Sport')
            return false
        elseif data.text:find('Style: ~g~Comfort!') then
            msg('Режим езды: {69F0AE}Comfort')
            return false
        end
    end
end

function sampev.onDisplayGameText(style, time, text)
    if text then
        if text:find('Style: ~r~Sport!') then
            msg('Режим езды: {FF5252}Sport')
            return false
        elseif text:find('Style: ~g~Comfort!') then
            msg('Режим езды: {69F0AE}Comfort')
            return false
        end
    end
end

function sampev.onTogglePlayerControllable(controllable)
    if CruiseControl.active and not controllable then
        stopCruiseControl()
    end
end

imgui.OnInitialize(function()
    imgui.GetIO().IniFilename = nil
    local r1, g1, b1 = color_to_float3(settings.theme.moonmonet or 40703)
    mmcolor = new.float[3](r1, g1, b1)
    local r2, g2, b2 = color_to_float3(settings.theme.message_color or 40703)
    msgcolor = new.float[3](r2, g2, b2)

    local config = imgui.ImFontConfig()
    config.MergeMode = true
    config.PixelSnapH = true
    local fontSize = math.floor(17 * (settings.cfg.custom_dpi or 1.0))
    if fontSize < 14 then fontSize = 14 end

    if fa_ok and fa and fa.get_font_data_base85 then
        local ranges = new.ImWchar[3](fa.min_range, fa.max_range, 0)
        imgui.GetIO().Fonts:AddFontFromMemoryCompressedBase85TTF(fa.get_font_data_base85('solid'), fontSize, config, ranges)
    end

    apply_theme()
end)

local function CenterText(text)
    local w = imgui.GetWindowWidth()
    local calc = imgui.CalcTextSize(text)
    imgui.SetCursorPosX((w - calc.x) * 0.5)
    imgui.Text(text)
end

local function CenterColumnText(text)
    local visible = text:match('(.+)##.+') or text
    imgui.SetCursorPosX((imgui.GetColumnOffset() + (imgui.GetColumnWidth() * 0.5)) - imgui.CalcTextSize(visible).x * 0.5)
    imgui.Text(text)
end

local function CenterColumnSmallButton(text)
    local visible = text:match('(.+)##.+') or text
    local btnWidth = imgui.CalcTextSize(visible).x + imgui.GetStyle().FramePadding.x * 2
    imgui.SetCursorPosX((imgui.GetColumnOffset() + (imgui.GetColumnWidth() * 0.5)) - btnWidth * 0.5)
    return imgui.SmallButton(text)
end

local function ColoredBadge(text, colorVec4)
    imgui.TextColored(colorVec4, text)
end

local function SectionHeader(title)
    imgui.Spacing()
    imgui.TextColored(themeCache.accentVec4, title)
    imgui.Separator()
    imgui.Spacing()
end

local function calcMoneyPerHour()
    local sec = elapsedSeconds[0]
    if sec < 30 then return 0 end
    local money = settings.cfg.show_session_only and sessionStats.money or (settings.stats.zarplatas or 0)
    return math.floor((money / sec) * 3600)
end

imgui.OnFrame(function() return InfoBarWin[0] end, function()
    imgui.SetNextWindowPos(imgui.ImVec2(settings.windows_pos.infobar.x, settings.windows_pos.infobar.y), imgui.Cond.FirstUseEver, imgui.ImVec2(0.5, 0.5))
    imgui.Begin('##TruckInfoBar', InfoBarWin, imgui.WindowFlags.NoResize + imgui.WindowFlags.NoTitleBar + imgui.WindowFlags.AlwaysAutoResize)

    local pos = imgui.GetWindowPos()
    local sz = imgui.GetWindowSize()
    settings.windows_pos.infobar.x = pos.x + sz.x * 0.5
    settings.windows_pos.infobar.y = pos.y + sz.y * 0.5

    local dispMoney = settings.cfg.show_session_only and sessionStats.money or (settings.stats.zarplatas or 0)
    local dispCrates = settings.cfg.show_session_only and sessionStats.crates or (settings.stats.boxing or 0)
    local dispTrips = settings.cfg.show_session_only and sessionStats.trips or (settings.stats.reys or 0)

    if settings.cfg.vremena then
        local stIcon = timerRunning and icon('PLAY') or icon('PAUSE')
        CenterText(stIcon .. u8(format_clock(elapsedSeconds[0])))
        imgui.Separator()
    end

    if settings.cfg.realtime then
        imgui.Text(icon('CLOCK') .. u8('Время: ') .. os.date('%H:%M:%S'))
    end

    if settings.cfg.zarplata then
        local tag = settings.cfg.show_session_only and u8(' (смена): ') or u8(': ')
        imgui.Text(icon('SACK_DOLLAR') .. u8('Доход') .. tag .. separator(dispMoney) .. '$')
    end

    if settings.cfg.zarplata_hour then
        imgui.Text(icon('CHART_LINE') .. u8('В час: ~') .. separator(calcMoneyPerHour()) .. '$/ч')
    end

    if settings.cfg.larci then
        imgui.Text(icon('BOX') .. u8('Ларцов: ') .. tostring(dispCrates) .. u8(' шт.'))
    end

    if settings.cfg.reisi then
        imgui.Text(icon('ROAD') .. u8('Рейсов: ') .. tostring(dispTrips))
    end

    if settings.cfg.innavigator then
        imgui.Text(icon('ROUTE') .. u8('Маршрут: ') .. u8(routeDirection))
    end

    if settings.cfg.invzvesh then
        imgui.Text(icon('TRUCK_RAMP_BOX') .. u8('Весы: '))
        imgui.SameLine(0, 0)
        if weightPassed then
            ColoredBadge(u8(weightStatus), imgui.ImVec4(0.35, 0.90, 0.45, 1.0))
        else
            ColoredBadge(u8(weightStatus), imgui.ImVec4(1.0, 0.45, 0.40, 1.0))
        end
    end

    if CruiseControl.active then
        imgui.TextColored(imgui.ImVec4(0.35, 0.90, 0.45, 1.0), icon('GAUGE_HIGH') .. u8('Круиз: Едет по GPS'))
    elseif CruiseControl.wait_point then
        imgui.TextColored(imgui.ImVec4(1.0, 0.80, 0.35, 1.0), icon('GAUGE_HIGH') .. u8('Круиз: Ждёт метку'))
    end

    imgui.End()
end)

imgui.OnFrame(function() return HelpBarWin[0] end, function()
    local scale = settings.cfg.custom_dpi or 1.0
    imgui.SetNextWindowPos(imgui.ImVec2(settings.windows_pos.helpbar.x, settings.windows_pos.helpbar.y), imgui.Cond.FirstUseEver, imgui.ImVec2(0.5, 0.5))
    imgui.PushStyleVarVec2(imgui.StyleVar.ItemSpacing, imgui.ImVec2(4 * scale, 3 * scale))
    imgui.PushStyleVarVec2(imgui.StyleVar.FramePadding, imgui.ImVec2(4 * scale, 2 * scale))
    imgui.Begin('##TruckHelpBar', HelpBarWin, imgui.WindowFlags.NoResize + imgui.WindowFlags.NoTitleBar + imgui.WindowFlags.AlwaysAutoResize + imgui.WindowFlags.NoBackground + imgui.WindowFlags.NoScrollbar)

    local pos = imgui.GetWindowPos()
    local sz = imgui.GetWindowSize()
    settings.windows_pos.helpbar.x = pos.x + sz.x * 0.5
    settings.windows_pos.helpbar.y = pos.y + sz.y * 0.5

    local btnW = 100 * scale
    local btnH = 25 * scale

    if settings.knopa.pochinka then
        if imgui.Button(icon('WRENCH') .. u8'Починить', imgui.ImVec2(btnW, btnH)) then
            sampSendChat('/repcar')
        end
    end

    if settings.knopa.fillcar then
        if imgui.Button(icon('GAS_PUMP') .. u8'Заправить', imgui.ImVec2(btnW, btnH)) then
            sampSendChat('/fillcar')
        end
    end

    if settings.knopa.key then
        if imgui.Button(icon('KEY') .. u8'Ключи', imgui.ImVec2(btnW, btnH)) then
            sampSendChat('/key')
        end
    end

    if settings.knopa.dveri then
        if imgui.Button(icon('DOOR_OPEN') .. u8'Двери', imgui.ImVec2(btnW, btnH)) then
            sampSendChat('/lock')
        end
    end

    if settings.knopa.rejim then
        if imgui.Button(icon('GAUGE_HIGH') .. u8'Режим', imgui.ImVec2(btnW, btnH)) then
            sampSendChat('/style')
        end
    end

    if settings.knopa.domk then
        if imgui.Button(icon('BLINDS_RAISED') .. u8'Домкрат', imgui.ImVec2(btnW, btnH)) then
            sampSendChat('/domkrat')
        end
    end

    if settings.knopa.lights then
        if imgui.Button(icon('LIGHTBULB') .. u8'Фары', imgui.ImVec2(btnW, btnH)) then
            sampSendChat('/lights')
        end
    end

    if settings.knopa.cruise then
        local cLabel = (CruiseControl.active or CruiseControl.wait_point) and (icon('GAUGE_HIGH') .. u8'Круиз: ВКЛ') or (icon('GAUGE_HIGH') .. u8'Круиз')
        if imgui.Button(cLabel, imgui.ImVec2(btnW, btnH)) then
            toggleCruise()
        end
    end

    imgui.End()
    imgui.PopStyleVar(2)
end)

imgui.OnFrame(function() return MainMenu[0] end, function()
    local scale = settings.cfg.custom_dpi or 1.0
    local winW = math.min(sizeX * 0.94, 720 * scale)
    local winH = math.min(sizeY * 0.90, 480 * scale)

    local menuCond = resetMainMenuPos and imgui.Cond.Always or imgui.Cond.FirstUseEver
    imgui.SetNextWindowPos(imgui.ImVec2(settings.windows_pos.mainmenu.x, settings.windows_pos.mainmenu.y), menuCond, imgui.ImVec2(0.5, 0.5))
    imgui.SetNextWindowSize(imgui.ImVec2(winW, winH), imgui.Cond.Always)
    resetMainMenuPos = false

    imgui.Begin(icon('TRUCK') .. u8'Truck Helper ' .. icon('TRUCK'), MainMenu, imgui.WindowFlags.NoCollapse + imgui.WindowFlags.NoResize)

    local mPos = imgui.GetWindowPos()
    local mSz = imgui.GetWindowSize()
    settings.windows_pos.mainmenu.x = mPos.x + mSz.x * 0.5
    settings.windows_pos.mainmenu.y = mPos.y + mSz.y * 0.5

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
        if imgui.Button(t.label, imgui.ImVec2(navBtnW, navBtnH)) then
            currentTab = t.id
        end
        if not isSelected then
            imgui.PopStyleColor()
        end
    end

    imgui.Spacing()

    if currentTab == 1 then
        if imgui.BeginChild('##Tab1Summary', imgui.ImVec2(0, 128 * scale), true) then
            CenterText(icon('COINS') .. u8'Сводка заработка и лута ' .. icon('COINS'))
            imgui.Separator()
            imgui.Spacing()
            imgui.Columns(2, '##summary_cols', false)
            imgui.TextColored(imgui.ImVec4(0.45, 0.85, 1.0, 1.0), icon('CLOCK') .. u8'Текущая сессия (смена):')
            imgui.Text(icon('SACK_DOLLAR') .. u8'Заработано: $' .. separator(sessionStats.money))
            imgui.Text(icon('ROAD') .. u8'Рейсов выполнено: ' .. tostring(sessionStats.trips))
            imgui.Text(icon('BOX') .. u8'Выпало ларцов: ' .. tostring(sessionStats.crates) .. u8(' шт.'))

            imgui.NextColumn()
            imgui.TextColored(imgui.ImVec4(0.45, 0.95, 0.55, 1.0), icon('CHART_LINE') .. u8'За всё время:')
            imgui.Text(icon('SACK_DOLLAR') .. u8'Заработано: $' .. separator(settings.stats.zarplatas))
            imgui.Text(icon('ROAD') .. u8'Рейсов выполнено: ' .. tostring(settings.stats.reys))
            imgui.Text(icon('BOX') .. u8'Выпало ларцов: ' .. tostring(settings.stats.boxing) .. u8(' шт.'))
            imgui.Columns(1)

            if settings.stats.crates_detail and next(settings.stats.crates_detail) ~= nil then
                imgui.Separator()
                local detailParts = {}
                for cName, cCount in pairs(settings.stats.crates_detail) do
                    table.insert(detailParts, cName .. ': ' .. tostring(cCount))
                end
                imgui.TextWrapped(u8('Детализация ларцов: ' .. table.concat(detailParts, ' | ')))
            end
            imgui.EndChild()
        end

        imgui.Spacing()

        if imgui.BeginChild('##Tab1Hud', imgui.ImVec2(0, 0), true) then
            CenterText(icon('DESKTOP') .. u8'Настройка инфобара и управление ' .. icon('DESKTOP'))
            imgui.Separator()
            imgui.Spacing()

            if imgui.Checkbox(u8'Показывать инфобар на экране', ui_infobar) then
                settings.cfg.show_infobar = ui_infobar[0]
                InfoBarWin[0] = ui_infobar[0]
                save()
            end
            imgui.SameLine()
            if imgui.Checkbox(u8'В инфобаре только текущая сессия', ui_session_only) then
                settings.cfg.show_session_only = ui_session_only[0]
                save()
            end

            imgui.Separator()
            imgui.Columns(2, '##hud_cols', false)
            if imgui.Checkbox(u8'Секундомер рейса', ui_vremena) then
                settings.cfg.vremena = ui_vremena[0]
                save()
            end
            if imgui.Checkbox(u8'Текущее время', ui_realtime) then
                settings.cfg.realtime = ui_realtime[0]
                save()
            end
            if imgui.Checkbox(u8'Заработок ($)', ui_zarplata) then
                settings.cfg.zarplata = ui_zarplata[0]
                save()
            end
            if imgui.Checkbox(u8'Прогноз дохода в час ($/ч)', ui_zarplata_hour) then
                settings.cfg.zarplata_hour = ui_zarplata_hour[0]
                save()
            end

            imgui.NextColumn()

            if imgui.Checkbox(u8'Счётчик ларцов', ui_larci) then
                settings.cfg.larci = ui_larci[0]
                save()
            end
            if imgui.Checkbox(u8'Количество рейсов', ui_reisi) then
                settings.cfg.reisi = ui_reisi[0]
                save()
            end
            if imgui.Checkbox(u8'Навигатор маршрута', ui_innavigator) then
                settings.cfg.innavigator = ui_innavigator[0]
                save()
            end
            if imgui.Checkbox(u8'Статус взвешивания', ui_invzvesh) then
                settings.cfg.invzvesh = ui_invzvesh[0]
                save()
            end
            imgui.Columns(1)

            imgui.Separator()
            imgui.Spacing()

            local actionW = (imgui.GetContentRegionAvail().x - 21 * scale) / 4
            local actionH = 34 * scale

            if imgui.Button(timerRunning and (icon('PAUSE') .. u8'Пауза') or (icon('PLAY') .. u8'Старт'), imgui.ImVec2(actionW, actionH)) then
                timerRunning = not timerRunning
            end
            imgui.SameLine()
            if imgui.Button(icon('ROTATE_LEFT') .. u8'Таймер: 0', imgui.ImVec2(actionW, actionH)) then
                elapsedSeconds[0] = 0
                settings.cfg.time = 0
                timerRunning = false
                save()
                msg('Секундомер обнулён.')
            end
            imgui.SameLine()
            if imgui.Button(icon('BROOM') .. u8'Сброс сессии', imgui.ImVec2(actionW, actionH)) then
                sessionStats.money = 0
                sessionStats.crates = 0
                sessionStats.trips = 0
                sessionStats.crates_detail = {}
                msg('Статистика текущей сессии обнулена!')
            end
            imgui.SameLine()
            if imgui.Button(icon('TRASH_CAN') .. u8'Сброс всего', imgui.ImVec2(actionW, actionH)) then
                settings.stats.reys = 0
                settings.stats.boxing = 0
                settings.stats.zarplatas = 0
                settings.stats.crates_detail = {}
                sessionStats.money = 0
                sessionStats.crates = 0
                sessionStats.trips = 0
                sessionStats.crates_detail = {}
                save()
                msg('Вся статистика полностью очищена!')
            end
            imgui.EndChild()
        end

    elseif currentTab == 2 then
        imgui.BeginChild('##Tab2Content', imgui.ImVec2(0, 0), true)
        local totalTripsAll = settings.stats.reys or 0
        local totalMoneyAll = settings.stats.zarplatas or 0
        local avgPerTrip = (totalTripsAll > 0) and math.floor(totalMoneyAll / totalTripsAll) or 0

        local bestDayIdx, bestDayMoney = 1, 0
        for d = 1, 7 do
            local wdData = historyDB.weekdays[tostring(d)]
            if wdData and (wdData.money or 0) > bestDayMoney then
                bestDayMoney = wdData.money
                bestDayIdx = d
            end
        end

        CenterText(icon('CHART_COLUMN') .. u8'Аналитика и прибыль по дням недели ' .. icon('CHART_COLUMN'))
        imgui.Separator()
        imgui.Spacing()

        imgui.Columns(3, '##analytics_kpi', false)
        imgui.TextColored(imgui.ImVec4(0.45, 0.85, 1.0, 1.0), icon('SACK_DOLLAR') .. u8'Средняя за 1 рейс:')
        imgui.Text('$' .. separator(avgPerTrip))
        imgui.NextColumn()
        imgui.TextColored(imgui.ImVec4(0.45, 0.95, 0.55, 1.0), icon('CHART_LINE') .. u8'Лучший день недели:')
        if bestDayMoney > 0 then
            imgui.Text(u8(weekdayNames[bestDayIdx]) .. ' ($' .. separator(bestDayMoney) .. ')')
        else
            imgui.Text(u8'Нет данных')
        end
        imgui.NextColumn()
        imgui.TextColored(imgui.ImVec4(1.0, 0.80, 0.35, 1.0), icon('BOOK') .. u8'Записей в базе логов:')
        imgui.Text(tostring(#historyDB.logs) .. u8(' шт.'))
        imgui.Columns(1)

        imgui.Spacing()

        if imgui.BeginTable('##WeekdaysTable', 5, imgui.TableFlags.Borders + imgui.TableFlags.RowBg + imgui.TableFlags.SizingStretchSame) then
            imgui.TableSetupColumn(u8'День недели')
            imgui.TableSetupColumn(u8'Общая прибыль')
            imgui.TableSetupColumn(u8'Рейсов')
            imgui.TableSetupColumn(u8'Средняя / рейс')
            imgui.TableSetupColumn(u8'Ларцов')
            imgui.TableHeadersRow()

            local todayIdx = getRuWeekdayIndex(os.time())
            for d = 1, 7 do
                local wd = historyDB.weekdays[tostring(d)] or { money = 0, trips = 0, crates = 0 }
                local dMoney = wd.money or 0
                local dTrips = wd.trips or 0
                local dCrates = wd.crates or 0
                local dAvg = (dTrips > 0) and math.floor(dMoney / dTrips) or 0

                imgui.TableNextRow()
                imgui.TableNextColumn()
                if d == todayIdx then
                    imgui.TextColored(imgui.ImVec4(0.35, 0.90, 0.45, 1.0), u8(weekdayNames[d] .. ' (сегодня)'))
                else
                    imgui.Text(u8(weekdayNames[d]))
                end

                imgui.TableNextColumn()
                imgui.Text('$' .. separator(dMoney))

                imgui.TableNextColumn()
                imgui.Text(tostring(dTrips))

                imgui.TableNextColumn()
                imgui.Text('$' .. separator(dAvg))

                imgui.TableNextColumn()
                imgui.Text(tostring(dCrates) .. u8(' шт.'))
            end
            imgui.EndTable()
        end

        SectionHeader(icon('CLOCK_ROTATE_LEFT') .. u8'Журнал событий и завершённых рейсов')

        local fBtnW = 86 * scale
        local fBtnH = 28 * scale
        local filters = {
            { id = 1, label = u8'Все' },
            { id = 2, label = u8'Рейсы' },
            { id = 3, label = u8'Ларцы' }
        }
        for i, flt in ipairs(filters) do
            if i > 1 then imgui.SameLine() end
            local active = (logFilterType == flt.id)
            if not active then
                imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.18, 0.20, 0.24, 0.85))
            end
            if imgui.Button(flt.label, imgui.ImVec2(fBtnW, fBtnH)) then
                logFilterType = flt.id
            end
            if not active then
                imgui.PopStyleColor()
            end
        end

        imgui.SameLine()
        imgui.PushItemWidth(160 * scale)
        imgui.InputTextWithHint('##LogSearch', u8'Поиск по логу...', logSearchBuf, 64)
        imgui.PopItemWidth()

        imgui.SameLine()
        if imgui.Button(icon('TRASH_CAN') .. u8'Очистить БД', imgui.ImVec2(115 * scale, fBtnH)) then
            imgui.OpenPopup('##confirm_clear_db')
        end

        imgui.SetNextWindowPos(imgui.ImVec2(sizeX * 0.5, sizeY * 0.5), imgui.Cond.Always, imgui.ImVec2(0.5, 0.5))
        if imgui.BeginPopupModal('##confirm_clear_db', nil, imgui.WindowFlags.AlwaysAutoResize + imgui.WindowFlags.NoTitleBar) then
            CenterText(u8'Очистить всю историю логов и статистику по дням недели?')
            imgui.Spacing()
            if imgui.Button(u8'Отмена', imgui.ImVec2(140 * scale, 30 * scale)) then
                imgui.CloseCurrentPopup()
            end
            imgui.SameLine()
            if imgui.Button(u8'Очистить БД', imgui.ImVec2(140 * scale, 30 * scale)) then
                historyDB.logs = {}
                tripsDB = {}
                cratesDB = {}
                for d = 1, 7 do
                    historyDB.weekdays[tostring(d)] = { money = 0, trips = 0, crates = 0 }
                end
                save_history_db()
                msg('База данных логов и статистики по дням очищена!')
                imgui.CloseCurrentPopup()
            end
            imgui.EndPopup()
        end

        imgui.Spacing()

        imgui.BeginChild('##LogsScrollRegion', imgui.ImVec2(0, 145 * scale), true)
        local searchQuery = ffi.string(logSearchBuf):lower()
        local shownCount = 0

        for _, entry in ipairs(historyDB.logs) do
            local passType = true
            if logFilterType == 2 and entry.type ~= 'trip' then
                passType = false
            elseif logFilterType == 3 and entry.type ~= 'crate' and (entry.items == nil or entry.items == '' or entry.items == 'Без ларцов') then
                passType = false
            end

            local wdShort = weekdayShort[entry.weekday or 1] or ''
            local prefix = string.format('[%s | %s %s] ', entry.time or '00:00:00', entry.date or '', wdShort)
            local fullLine = prefix .. (entry.text or '')

            local passSearch = true
            if #searchQuery > 0 then
                if not u8(fullLine):lower():find(searchQuery, 1, true) then
                    passSearch = false
                end
            end

            if passType and passSearch then
                shownCount = shownCount + 1
                local timeColor = imgui.ImVec4(0.55, 0.80, 1.0, 1.0)
                local textColor = imgui.ImVec4(0.95, 0.95, 0.95, 1.0)

                if entry.type == 'trip' then
                    textColor = imgui.ImVec4(0.45, 0.95, 0.55, 1.0)
                elseif entry.type == 'crate' then
                    textColor = imgui.ImVec4(1.0, 0.82, 0.35, 1.0)
                elseif entry.type == 'bonus' then
                    textColor = imgui.ImVec4(0.45, 0.88, 1.0, 1.0)
                end

                imgui.TextColored(timeColor, u8(prefix))
                imgui.SameLine(0, 0)
                imgui.TextColored(textColor, u8(entry.text or ''))
            end
        end

        if shownCount == 0 then
            CenterText(u8'Записи в логе отсутствуют. Завершите рейс, чтобы увидеть статистику.')
        end

        imgui.EndChild()
        imgui.EndChild()

    elseif currentTab == 3 then
        imgui.BeginChild('##Tab3Buttons', imgui.ImVec2(0, 0), true)
        CenterText(icon('MOBILE_SCREEN') .. u8'Сенсорная панель быстрых команд ' .. icon('MOBILE_SCREEN'))
        imgui.Separator()
        imgui.Spacing()

        if imgui.Checkbox(u8'Показывать панель быстрых кнопок на экране', ui_helpbar) then
            settings.cfg.show_helpbar = ui_helpbar[0]
            HelpBarWin[0] = ui_helpbar[0]
            save()
        end
        imgui.Separator()
        imgui.Spacing()

        imgui.Columns(2, '##btn_cols', false)
        if imgui.Checkbox(icon('WRENCH') .. u8'Кнопка [ Починка /repcar ]', ui_btn_pochinka) then
            settings.knopa.pochinka = ui_btn_pochinka[0]
            save()
        end
        imgui.Spacing()
        if imgui.Checkbox(icon('GAS_PUMP') .. u8'Кнопка [ Заправка /fillcar ]', ui_btn_fillcar) then
            settings.knopa.fillcar = ui_btn_fillcar[0]
            save()
        end
        imgui.Spacing()
        if imgui.Checkbox(icon('KEY') .. u8'Кнопка [ Ключи /key ]', ui_btn_key) then
            settings.knopa.key = ui_btn_key[0]
            save()
        end
        imgui.Spacing()
        if imgui.Checkbox(icon('DOOR_OPEN') .. u8'Кнопка [ Двери /lock ]', ui_btn_dveri) then
            settings.knopa.dveri = ui_btn_dveri[0]
            save()
        end

        imgui.NextColumn()

        if imgui.Checkbox(icon('GAUGE_HIGH') .. u8'Кнопка [ Режим /style ]', ui_btn_rejim) then
            settings.knopa.rejim = ui_btn_rejim[0]
            save()
        end
        imgui.Spacing()
        if imgui.Checkbox(icon('BLINDS_RAISED') .. u8'Кнопка [ Домкрат /domkrat ]', ui_btn_domk) then
            settings.knopa.domk = ui_btn_domk[0]
            save()
        end
        imgui.Spacing()
        if imgui.Checkbox(icon('LIGHTBULB') .. u8'Кнопка [ Фары /lights ]', ui_btn_lights) then
            settings.knopa.lights = ui_btn_lights[0]
            save()
        end
        imgui.Spacing()
        if imgui.Checkbox(icon('GAUGE_HIGH') .. u8'Кнопка [ Круиз-контроль ]', ui_btn_cruise) then
            settings.knopa.cruise = ui_btn_cruise[0]
            save()
        end
        imgui.Columns(1)
        imgui.EndChild()

    elseif currentTab == 4 then
        imgui.BeginChild('##Tab4Auto', imgui.ImVec2(0, 0), true)
        CenterText(icon('BOLT') .. u8'Автоматизация и помощник в дороге ' .. icon('BOLT'))
        imgui.Separator()
        imgui.Spacing()

        if imgui.Checkbox(u8'Авто-пропуск диалогов дальнобойщика', ui_skipdialogi) then
            settings.cfg.skipdialogi = ui_skipdialogi[0]
            save()
            msg('Авто-пропуск диалогов ' .. (ui_skipdialogi[0] and 'включён.' or 'выключен.'))
        end
        imgui.Spacing()
        if imgui.Checkbox(u8'Авто-включение двигателя и фар при посадке', ui_auto_engine) then
            settings.cfg.auto_engine_lights = ui_auto_engine[0]
            save()
        end

        imgui.Spacing()
        imgui.Separator()
        imgui.Spacing()

        imgui.Text(icon('GAUGE_HIGH') .. u8'Адаптивный круиз-контроль по GPS (/dbcruise):')
        imgui.TextDisabled(u8'Введите /dbcruise или нажмите кнопку "Круиз", затем поставьте метку на карте — авто само доедет по дорогам.')


        imgui.EndChild()

    elseif currentTab == 5 then
        local infoBlockH = 126 * scale
        if imgui.BeginChild('##AboutInfoBlock', imgui.ImVec2(0, infoBlockH), true) then
            CenterText(icon('CIRCLE_INFO') .. u8'Дополнительная информация о хелпере ' .. icon('CIRCLE_INFO'))
            imgui.Separator()
            imgui.Spacing()
            imgui.Text(icon('USER') .. u8'Разработчик хелпера: AxelDevv')
            imgui.Separator()
            imgui.Text(icon('CODE_BRANCH') .. u8'Версия хелпера: ' .. tostring(thisScript().version))
            imgui.Separator()
            imgui.Text(icon('TERMINAL') .. u8'Команды: /db — меню, /calc [пример] — калькулятор, /dbcruise — автопилот по метке')
            imgui.Separator()
            imgui.Text(icon('HEADSET') .. u8'Техническая поддержка:')
            imgui.SameLine()
            if imgui.SmallButton(u8'Telegram') then
                openLink('https://t.me/Jake_S2')
            end
            imgui.SameLine()
            imgui.Text('/')
            imgui.SameLine()
            if imgui.SmallButton(u8'BlastHack') then
                openLink('https://www.blast.hk/threads/217684/')
            end

            imgui.EndChild()
        end

        imgui.Spacing()

        local uiBlockH = 142 * scale
        if imgui.BeginChild('##AboutUiBlock', imgui.ImVec2(0, uiBlockH), true) then
            CenterText(icon('PALETTE') .. u8'Настройки интерфейса ' .. icon('PALETTE'))
            imgui.Separator()
            imgui.Columns(4, '##ui_settings_cols', true)

            CenterColumnText(icon('BRUSH') .. u8'Цвет')
            if monet_ok then
                local function update_moonmonet_color()
                    local r, g, b = mmcolor[0] * 255, mmcolor[1] * 255, mmcolor[2] * 255
                    local argb = join_argb(0, r, g, b)
                    settings.theme.mode = 0
                    ui_theme_mode[0] = 0
                    settings.theme.moonmonet = argb
                    settings.theme.message_color = argb
                    msgcolor[0], msgcolor[1], msgcolor[2] = color_to_float3(argb)
                    apply_theme()
                    save()
                end
                if imgui.RadioButtonIntPtr(u8' Custom', ui_theme_mode, 0) then
                    update_moonmonet_color()
                end
                imgui.SameLine()
                if imgui.ColorEdit3('##mm_color_picker', mmcolor, imgui.ColorEditFlags.NoInputs) then
                    if ui_theme_mode[0] == 0 then
                        update_moonmonet_color()
                    end
                end
            else
                if imgui.RadioButtonIntPtr(u8' Custom', ui_theme_mode, 0) then
                    ui_theme_mode[0] = settings.theme.mode
                    msg('Установите библиотеку MoonMonet!')
                end
            end
            if imgui.RadioButtonIntPtr(u8' Dark Theme', ui_theme_mode, 1) then
                settings.theme.mode = 1
                save()
                apply_dark_theme()
            end
            if imgui.RadioButtonIntPtr(u8' White Theme', ui_theme_mode, 2) then
                settings.theme.mode = 2
                save()
                apply_white_theme()
            end

            imgui.NextColumn()

            CenterColumnText(icon('DROPLET') .. u8'Прозрачность')
            imgui.PushItemWidth(imgui.GetColumnWidth() - 14 * scale)
            imgui.SliderInt('##slider_transparent', ui_transparent, 20, 100, '%d%%')
            imgui.PopItemWidth()
            if settings.cfg.transparent ~= ui_transparent[0] then
                if CenterColumnSmallButton(icon('CIRCLE_ARROW_RIGHT') .. u8'Применить ' .. icon('CIRCLE_ARROW_LEFT') .. '##apply_alpha') then
                    settings.cfg.transparent = ui_transparent[0]
                    save()
                    apply_theme()
                end
            end

            imgui.NextColumn()

            CenterColumnText(icon('MESSAGE') .. u8'Цвет сообщений')
            if ui_theme_mode[0] == 0 then
                CenterColumnText(u8'Дублирование Custom')
                CenterColumnText(u8'Менять в Dark/White')
            else
                imgui.SetCursorPosX(imgui.GetColumnOffset() + (imgui.GetColumnWidth() - 24 * scale) * 0.5)
                if imgui.ColorEdit3('##msg_color_picker', msgcolor, imgui.ColorEditFlags.NoInputs) then
                    local r, g, b = msgcolor[0] * 255, msgcolor[1] * 255, msgcolor[2] * 255
                    local argb = join_argb(0, r, g, b)
                    settings.theme.message_color = argb
                    syncChatColorFromArgb(argb)
                    save()
                end
            end

            imgui.NextColumn()

            CenterColumnText(icon('MAXIMIZE') .. u8'Размер')
            imgui.PushItemWidth(imgui.GetColumnWidth() - 14 * scale)
            imgui.SliderFloat('##slider_dpi', ui_dpi, 0.5, 2.5, '%.3f')
            imgui.PopItemWidth()
            if settings.cfg.custom_dpi ~= tonumber(string.format('%.3f', ui_dpi[0])) then
                if CenterColumnSmallButton(icon('CIRCLE_ARROW_RIGHT') .. u8'Применить ' .. icon('CIRCLE_ARROW_LEFT') .. '##apply_dpi') then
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
                    local new_dpi = tonumber(string.format('%.3f', ui_dpi[0]))
                    settings.cfg.custom_dpi = new_dpi
                    save()
                    msg('Размер интерфейса изменён! Перезагрузка скрипта...')
                    reload_script = true
                    imgui.CloseCurrentPopup()
                    lua_thread.create(function()
                        wait(200)
                        thisScript():reload()
                    end)
                end
                imgui.EndPopup()
            end

            imgui.Columns(1)
            imgui.EndChild()
        end

        imgui.Spacing()

        local availSysW = imgui.GetContentRegionAvail().x
        local sysW = (availSysW - 14 * scale) / 3
        local sysH = 32 * scale

        if imgui.Button(icon('ROTATE_RIGHT') .. u8'Перезагрузить', imgui.ImVec2(sysW, sysH)) then
            reload_script = true
            thisScript():reload()
        end
        imgui.SameLine()
        if imgui.Button(icon('CLOUD_ARROW_DOWN') .. u8'Проверить обновления', imgui.ImVec2(sysW, sysH)) then
            msg('Проверка обновлений...')
            check_update()
        end
        imgui.SameLine()
        if imgui.Button(icon('POWER_OFF') .. u8'Отключить хелпер', imgui.ImVec2(sysW, sysH)) then
            imgui.OpenPopup('##confirm_unload')
        end

        imgui.Spacing()
        if imgui.Button(icon('ARROWS_ROTATE') .. u8'Сбросить позицию и размер окна хелпера', imgui.ImVec2(availSysW, 30 * scale)) then
            settings.windows_pos.mainmenu = { x = sizeX * 0.50, y = sizeY * 0.50 }
            settings.cfg.custom_dpi = calcDefaultDpi()
            settings.cfg.autofind_dpi = true
            ui_dpi[0] = settings.cfg.custom_dpi
            resetMainMenuPos = true
            save()
            msg('Позиция и размер окна хелпера сброшены до стандартных! Перезагрузка...')
            reload_script = true
            lua_thread.create(function()
                wait(200)
                thisScript():reload()
            end)
        end

        imgui.SetNextWindowPos(imgui.ImVec2(sizeX * 0.5, sizeY * 0.5), imgui.Cond.Always, imgui.ImVec2(0.5, 0.5))
        if imgui.BeginPopupModal('##confirm_unload', nil, imgui.WindowFlags.AlwaysAutoResize + imgui.WindowFlags.NoTitleBar) then
            CenterText(u8'Вы действительно хотите выгрузить Truck Helper?')
            imgui.Spacing()
            if imgui.Button(u8'Отмена', imgui.ImVec2(140 * scale, 30 * scale)) then
                imgui.CloseCurrentPopup()
            end
            imgui.SameLine()
            if imgui.Button(u8'Выгрузить', imgui.ImVec2(140 * scale, 30 * scale)) then
                reload_script = true
                msg('Хелпер выгружен.')
                thisScript():unload()
            end
            imgui.EndPopup()
        end
    end

    imgui.End()
end)

imgui.OnFrame(function() return FoundUpdateWin[0] end, function()
    local scale = settings.cfg.custom_dpi or 1.0
    imgui.SetNextWindowPos(imgui.ImVec2(sizeX * 0.5, sizeY * 0.5), imgui.Cond.FirstUseEver, imgui.ImVec2(0.5, 0.5))
    imgui.Begin(icon('CIRCLE_INFO') .. u8'Доступно обновление##update', FoundUpdateWin, imgui.WindowFlags.NoCollapse + imgui.WindowFlags.NoResize + imgui.WindowFlags.AlwaysAutoResize)
    CenterText(u8'Установлена версия: ' .. tostring(thisScript().version) .. '  |  Новая версия: ' .. updateVer)
    imgui.Separator()
    imgui.Text(u8(updateInfoText))
    imgui.Separator()
    if imgui.Button(icon('CIRCLE_XMARK') .. u8'Позже', imgui.ImVec2(180 * scale, 32 * scale)) then
        FoundUpdateWin[0] = false
    end
    imgui.SameLine()
    if imgui.Button(icon('DOWNLOAD') .. u8'Обновить сейчас', imgui.ImVec2(180 * scale, 32 * scale)) then
        download_helper = true
        downloadFileFromUrlToPath(updateUrl, pathHelper)
        FoundUpdateWin[0] = false
    end
    imgui.End()
end)

local function isValidBlip(ok, x, y)
    if not ok or not x or not y then return false end
    if math.abs(x) < 1.0 and math.abs(y) < 1.0 then return false end
    return true
end

local function stopCruiseControl()
    CruiseControl.active = false
    CruiseControl.wait_point = false
    clearCharTasks(PLAYER_PED)
    if isCharInAnyCar(PLAYER_PED) then
        local car = storeCarCharIsInNoSave(PLAYER_PED)
        setCarCruiseSpeed(car, 0.0)
        taskWarpCharIntoCarAsDriver(PLAYER_PED, car)
    end
end

local function applyMobileAutoDrive(car, tx, ty, tz)
    setCarEngineOn(car, true)
    taskCarDriveToCoord(PLAYER_PED, car, tx, ty, tz, 28.0, 2, 0, 7)

    if IS_MOBILE then
        local cx, cy, cz = getCarCoordinates(car)
        local dx, dy = tx - cx, ty - cy
        local dist = math.sqrt(dx * dx + dy * dy)
        if dist > 3.0 then
            local targetHeading = math.deg(math.atan2(-dx, dy)) % 360
            local currentHeading = getCarHeading(car) % 360
            local diff = ((targetHeading - currentHeading + 540) % 360) - 180

            setGameKeyState(16, 255) -- W / Газ (наземный транспорт)
            if diff > 12.0 then
                setGameKeyState(0, -128) -- Поворот влево
            elseif diff < -12.0 then
                setGameKeyState(0, 128)  -- Поворот вправо
            else
                setGameKeyState(0, 0)
            end
        end
    end
end

local function startCruiseToPoint(bx, by, bz)
    CruiseControl.point = { x = bx, y = by, z = bz or 0 }
    CruiseControl.wait_point = false
    msg('Координаты места назначения успешно получены!')
    lua_thread.create(function()
        while isGamePaused() or isPauseMenuActive() do wait(100) end
        sampSendChat('/me включает в своём тс адаптивный CRUISE CONTROL и настраивает GPS навигатор')
        wait(2500)
        if not isCharInAnyCar(PLAYER_PED) then return end
        sampSendChat('/do На экране загорается надпись "GPS маршрут успешно проложен, можно ехать".')
        CruiseControl.active = true
        wait(2500)
        if CruiseControl.active then
            sampSendChat('/do Водитель держит руки на руле, CRUISE CONTROL поддерживает скорость тс.')
        end
    end)
end

function toggleCruise()
    if CruiseControl.active or CruiseControl.wait_point then
        stopCruiseControl()
        msg('Режим "CRUISE CONTROL" отключен!')
        return
    end

    if not isCharInAnyCar(PLAYER_PED) then
        msg('Вы должны находиться в транспортном средстве!')
        return
    end

    local car = storeCarCharIsInNoSave(PLAYER_PED)
    if not isCarEngineOn(car) then
        msg('Заведите двигатель вашего транспортного средства!')
        return
    end

    if getDriverOfCar(car) ~= PLAYER_PED then
        msg('Вы должны быть водителем транспортного средства!')
        return
    end

    local okBlip, bx, by, bz = getTargetBlipCoordinates()
    if isValidBlip(okBlip, bx, by) then
        startCruiseToPoint(bx, by, bz)
        return
    end

    CruiseControl.point = { x = 0, y = 0, z = 0 }
    CruiseControl.wait_point = true
    msg('Откройте карту и поставьте метку, куда нужно доехать.')
end

function main()
    if not isSampfuncsLoaded() or not isSampLoaded() then return end
    while not isSampAvailable() do wait(100) end
    while not sampIsLocalPlayerSpawned() do wait(100) end

    sampRegisterChatCommand('db', function()
        MainMenu[0] = not MainMenu[0]
    end)

    sampRegisterChatCommand('fixsize', function()
        settings.cfg.custom_dpi = calcDefaultDpi()
        settings.cfg.autofind_dpi = true
        ui_dpi[0] = settings.cfg.custom_dpi
        save()
        msg('Размер интерфейса сброшен до стандартного! Перезагрузка...')
        reload_script = true
        lua_thread.create(function()
            wait(200)
            thisScript():reload()
        end)
    end)

    sampRegisterChatCommand('dbcruise', function()
        toggleCruise()
    end)

    sampRegisterChatCommand('calc', function(arg)
        if not arg or #arg == 0 then
            return msg('Использование: ' .. themeCache.hex .. '/calc [пример] {FFFFFF}(например: /calc 450000 * 5)')
        end
        local res = safeEvalMath(arg)
        if res then
            msg(arg .. ' = ' .. themeCache.hex .. separator(res) .. (res % 1 ~= 0 and string.format(' (%.2f)', res) or ''))
        else
            msg('{FF5252}Некорректное математическое выражение!')
        end
    end)

    lua_thread.create(function()
        while true do
            wait(1000)
            if timerRunning then
                elapsedSeconds[0] = elapsedSeconds[0] + 1
                settings.cfg.time = elapsedSeconds[0]
                if (os.clock() - lastSaveClock) >= 15 then
                    save()
                    lastSaveClock = os.clock()
                end
            end
        end
    end)

    local wasInCar = false
    lua_thread.create(function()
        while true do
            wait(100)
            local inCar = isCharInAnyCar(PLAYER_PED)
            if inCar then
                local car = storeCarCharIsInNoSave(PLAYER_PED)
                if getDriverOfCar(car) == PLAYER_PED then
                    if not wasInCar and settings.cfg.auto_engine_lights then
                        wait(400)
                        if not isCarEngineOn(car) then
                            sampSendChat('/engine')
                        end
                        wait(300)
                        sampSendChat('/lights')
                    end
                end
            end
            wasInCar = inCar

            if CruiseControl.wait_point then
                local okBlip, bx, by, bz = getTargetBlipCoordinates()
                if isValidBlip(okBlip, bx, by) then
                    startCruiseToPoint(bx, by, bz)
                end
            end

            if CruiseControl.active then
                if not isCharInAnyCar(PLAYER_PED) then
                    msg('Вы должны находиться в транспортном средстве!')
                    stopCruiseControl()
                elseif not isCarEngineOn(storeCarCharIsInNoSave(PLAYER_PED)) then
                    msg('Двигатель вашего транспортного средства заглох!')
                    stopCruiseControl()
                elseif locateCharInCar2d(PLAYER_PED, CruiseControl.point.x, CruiseControl.point.y, 15, 15, false) then
                    sampSendChat('/me приехав к пункту назначения отключает в тс адаптивный CRUISE CONTROL')
                    stopCruiseControl()
                else
                    local car = storeCarCharIsInNoSave(PLAYER_PED)
                    applyMobileAutoDrive(car, CruiseControl.point.x, CruiseControl.point.y, CruiseControl.point.z)
                end
            end
        end
    end)

    msg('Загрузка успешно завершена! Открыть меню: ' .. themeCache.hex .. '/db')
    check_update()

    wait(-1)
end

function onScriptTerminate(script, game_quit)
    if script == thisScript() then
        flushCompletedTrip()
        save()
        save_history_db()
        if not game_quit and not reload_script then
            print('[Truck Helper] Скрипт был неожиданно остановлен.')
        end
    end
end
