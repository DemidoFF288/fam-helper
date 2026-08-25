script_name("Family Helper CEF")
script_author("Gemini")

local ffi = require 'ffi'
local imgui = require 'mimgui'
local sampev = require 'samp.events'
local inicfg = require 'inicfg'
local encoding = require 'encoding'
encoding.default = 'CP1251'
local u8 = encoding.UTF8

-- Настройки системы автообновления
local CURRENT_VERSION = "1.0.1"
local VERSION_URL = "https://raw.githubusercontent.com/DemidoFF288/fam-helper/main/version.json" -- Замени на свою сырую ссылку на version.json

-- Конфиг настроек
local cfg_data = {
    settings = {
        autoinvite = false,
        notifications = true
    }
}
local main_ini = inicfg.load(cfg_data, 'family_helper.ini')
if not main_ini then inicfg.save(cfg_data, 'family_helper.ini') main_ini = cfg_data end

-- Заметки
local function load_notes()
    local file = io.open(getWorkingDirectory() .. '/config/family_notes.txt', 'r')
    if file then
        local content = file:read('*a')
        file:close()
        return content
    end
    return "Заметки семьи..."
end

local function save_notes_to_file(text)
    local file = io.open(getWorkingDirectory() .. '/config/family_notes.txt', 'w+')
    if file then
        file:write(text)
        file:close()
    end
end

-- Переменные интерфейса и авторизации
local is_authorized = false
local auth_win_state = imgui.new.bool(true)
local win_state = imgui.new.bool(false)
local active_tab = 1
local TARGET_WIDTH, TARGET_HEIGHT = 720, 480

-- Буферы ввода для авторизации
local login_buf = imgui.new.char[64]('')
local pass_buf = imgui.new.char[64]('')
local auth_error = imgui.new.bool(false)

-- Капча и отслеживание победителя
local captcha_win_state = imgui.new.bool(false)
local captcha_text_buf = imgui.new.char[128]('')
local captcha_prize_buf = imgui.new.char[128]('')

-- Активная капча для проверки в чате
local active_captcha = {
    word = "",
    prize = "",
    active = false
}

local input_id = imgui.new.char[16]('')
local notes_buf = imgui.new.char[4096](load_notes())

local cfg_autoinvite = imgui.new.bool(main_ini.settings.autoinvite)
local cfg_notifications = imgui.new.bool(main_ini.settings.notifications)

local function save_config()
    main_ini.settings.autoinvite = cfg_autoinvite[0]
    main_ini.settings.notifications = cfg_notifications[0]
    inicfg.save(main_ini, 'family_helper.ini')
end

local function toggle_window()
    if is_authorized then
        win_state[0] = not win_state[0]
    else
        auth_win_state[0] = true
    end
end

local function toggle_captcha_window()
    captcha_win_state[0] = not captcha_win_state[0]
end

local function trim(s)
    return s:match("^%s*(.-)%s*$")
end

-- Функции системы автообновления
local function check_for_updates()
    local ros, response = pcall(function()
        local requests = require('requests')
        return requests.get(VERSION_URL, {timeout = 5})
    end)
    
    if ros and response and response.status_code == 200 then
        local success, data = pcall(function() return decodeJson(response.text) end)
        if success and data and data.version then
            if data.version ~= CURRENT_VERSION then
                return data
            end
        end
    end
    return nil
end

local function download_and_apply_update(update_info)
    lua_thread.create(function()
        sampAddChatMessage("{A0A0A0}[FamHelper]{FFFFFF} Найдено обновление! Загрузка...", -1)
        
        local ros, response = pcall(function()
            local requests = require('requests')
            return requests.get(update_info.download_url, {timeout = 10})
        end)
        
        if ros and response and response.status_code == 200 then
            local script_path = thisScript().path
            local file = io.open(script_path, "w+b")
            if file then
                file:write(response.text)
                file:close()
                sampAddChatMessage("{A0A0A0}[FamHelper]{FFFFFF} Обновление успешно установлено! Перезапуск скрипта...", -1)
                thisScript():reload()
            else
                sampAddChatMessage("{A0A0A0}[FamHelper]{FFFFFF} Ошибка: не удалось обновить файл скрипта.", -1)
            end
        else
            sampAddChatMessage("{A0A0A0}[FamHelper]{FFFFFF} Ошибка загрузки обновления.", -1)
        end
    end)
end

-- Обработчик сообщений в чате (Автоинвайт + Определение победителя капчи)
function sampev.onServerMessage(color, text)
    -- 1. Логика определения победителя капчи
    if active_captcha.active then
        if text:find("%[Семья%]") then
            local clean_text = text:gsub("{%x%x%x%x%x%x}", "")
            local name_surname, player_id, msg_text = clean_text:match("%[Семья%].-([%w_]+)%[(%d+)%]:%s*(.*)")
            
            if name_surname and player_id and msg_text then
                local user_answer = trim(msg_text)
                if user_answer:lower() == active_captcha.word:lower() then
                    active_captcha.active = false
                    local win_msg = string.format("Игрок %s [%s] первый ввел капчу и получил приз: %s!", name_surname, player_id, active_captcha.prize)
                    sampAddChatMessage("{A0A0A0}[FamHelper]{FFFFFF} " .. win_msg, -1)
                    sampSendChat("/fam " .. win_msg)
                end
            end
        end
    end

    -- 2. Логика автоинвайта
    if cfg_autoinvite[0] then
        local lower_text = text:lower()
        local keywords = { "Прими в фаму", "Инвайт", "Пригласи", "Дай инвайт", "Инв в фаму", "Прими в семью", "прими в фаму", "инвайт", "пригласи", "дай инвайт", "инв в фаму", "прими в семью" }
        for _, word in ipairs(keywords) do
            if lower_text:find(word) then
                local playerId = text:match("%[(%d+)%]") or text:match("_%w+ %[(%d+)%]")
                if playerId then
                    sampSendChat("/faminvite " .. playerId)
                    if cfg_notifications[0] then
                        sampAddChatMessage("{A0A0A0}[FamHelper]{FFFFFF} Автоинвайт отправлен игроку ID: " .. playerId, -1)
                    end
                    break
                end
            end
        end
    end
end

imgui.OnInitialize(function()
    local style = imgui.GetStyle()
    style.WindowRounding = 8.0
    style.ChildRounding = 6.0
    style.FrameRounding = 5.0
    style.PopupRounding = 5.0
    style.ScrollbarRounding = 5.0
    style.GrabRounding = 5.0

    style.WindowBorderSize = 1.5
    style.FrameBorderSize = 1.0

    local colors = style.Colors
    colors[imgui.Col.WindowBg]         = imgui.ImVec4(0.08, 0.08, 0.09, 0.92)
    colors[imgui.Col.Border]             = imgui.ImVec4(0.55, 0.55, 0.60, 0.90)
    colors[imgui.Col.ChildBg]            = imgui.ImVec4(0.12, 0.12, 0.14, 0.65)
    colors[imgui.Col.FrameBg]            = imgui.ImVec4(0.18, 0.18, 0.20, 0.85)
    colors[imgui.Col.FrameBgHovered]     = imgui.ImVec4(0.26, 0.26, 0.29, 0.95)
    colors[imgui.Col.FrameBgActive]      = imgui.ImVec4(0.35, 0.35, 0.38, 1.00)
    colors[imgui.Col.Button]             = imgui.ImVec4(0.20, 0.20, 0.22, 0.85)
    colors[imgui.Col.ButtonHovered]      = imgui.ImVec4(0.35, 0.35, 0.38, 1.00)
    colors[imgui.Col.ButtonActive]       = imgui.ImVec4(0.45, 0.45, 0.48, 1.00)
    colors[imgui.Col.Header]             = imgui.ImVec4(0.25, 0.25, 0.28, 0.85)
    colors[imgui.Col.HeaderHovered]      = imgui.ImVec4(0.35, 0.35, 0.38, 1.00)
    colors[imgui.Col.HeaderActive]       = imgui.ImVec4(0.45, 0.45, 0.48, 1.00)
    colors[imgui.Col.TitleBg]            = imgui.ImVec4(0.10, 0.10, 0.11, 0.95)
    colors[imgui.Col.TitleBgActive]      = imgui.ImVec4(0.14, 0.14, 0.15, 1.00)
    colors[imgui.Col.TitleBgCollapsed]   = imgui.ImVec4(0.10, 0.10, 0.11, 0.95)
    colors[imgui.Col.CheckMark]          = imgui.ImVec4(0.80, 0.80, 0.85, 1.00)
    colors[imgui.Col.SliderGrab]         = imgui.ImVec4(0.45, 0.45, 0.48, 1.00)
    colors[imgui.Col.SliderGrabActive]   = imgui.ImVec4(0.70, 0.70, 0.75, 1.00)
end)

function main()
    while not isSampAvailable() do wait(100) end
    
    -- Проверка обновлений при запуске
    local update_data = check_for_updates()
    if update_data then
        download_and_apply_update(update_data)
    end

    sampRegisterChatCommand("fhelp", toggle_window)
    sampRegisterChatCommand("captcha", toggle_captcha_window)
    sampAddChatMessage("{A0A0A0}[FamHelper]{FFFFFF} Запущен! Пройдите авторизацию.", -1)

    while true do
        wait(0)
        if isKeyJustPressed(0x71) and not sampIsChatInputActive() and not sampIsDialogActive() then
            toggle_window()
        end
    end
end

-- Окно Авторизации
imgui.OnFrame(function() return auth_win_state[0] and not is_authorized end, function(player)
    local sw, sh = getScreenResolution()
    imgui.SetNextWindowPos(imgui.ImVec2(sw / 2, sh / 2), imgui.Cond.Always, imgui.ImVec2(0.5, 0.5))
    imgui.SetNextWindowSize(imgui.ImVec2(360, 240), imgui.Cond.Always)
    
    if imgui.Begin(u8"Авторизация | Family Helper", auth_win_state, imgui.WindowFlags.NoCollapse + imgui.WindowFlags.NoResize) then
        local window_width = imgui.GetWindowWidth()
        
        local function center_text(text)
            local text_width = imgui.CalcTextSize(text).x
            imgui.SetCursorPosX((window_width - text_width) * 0.5)
            imgui.Text(text)
        end

        center_text(u8"Введите данные для входа:")
        imgui.Spacing()
        imgui.Spacing()
        
        center_text(u8"Логин:")
        local input_width = 240
        imgui.SetCursorPosX((window_width - input_width) * 0.5)
        imgui.PushItemWidth(input_width)
        imgui.InputText("##login", login_buf, 64)
        imgui.PopItemWidth()
        imgui.Spacing()
        
        center_text(u8"Пароль:")
        imgui.SetCursorPosX((window_width - input_width) * 0.5)
        imgui.PushItemWidth(input_width)
        imgui.InputText("##password", pass_buf, 64, imgui.InputTextFlags.Password)
        imgui.PopItemWidth()
        imgui.Spacing()
        
        if auth_error[0] then
            imgui.PushStyleColor(imgui.Col.Text, imgui.ImVec4(0.9, 0.3, 0.3, 1.0))
            center_text(u8"Неверный логин или пароль!")
            imgui.PopStyleColor()
            imgui.Spacing()
        end
        
        imgui.SetCursorPosX((window_width - input_width) * 0.5)
        if imgui.Button(u8"Войти", imgui.ImVec2(input_width, 35)) then
            local login = ffi.string(login_buf)
            local pass = ffi.string(pass_buf)
            if login == "admin" and pass == "12345" or (#login > 0 and #pass > 0) then
                is_authorized = true
                auth_win_state[0] = false
                win_state[0] = true
                sampAddChatMessage("{A0A0A0}[FamHelper]{FFFFFF} Успешная авторизация!", -1)
            else
                auth_error[0] = true
            end
        end
        imgui.End()
    end
end)

-- Окно Капчи
imgui.OnFrame(function() return captcha_win_state[0] and is_authorized end, function(player)
    imgui.SetNextWindowSize(imgui.ImVec2(360, 240), imgui.Cond.Always)
    if imgui.Begin(u8"Запуск Капчи | Family Helper", captcha_win_state, imgui.WindowFlags.NoCollapse + imgui.WindowFlags.NoResize) then
        imgui.Text(u8"Текст капчи:")
        imgui.InputText("##captcha_text", captcha_text_buf, 128)
        imgui.Spacing()
        imgui.Text(u8"Название / Сумма приза:")
        imgui.InputText("##captcha_prize", captcha_prize_buf, 128)
        imgui.Spacing()
        if imgui.Button(u8"Запустить капчу в /fam", imgui.ImVec2(200, 32)) then
            local word = ffi.string(captcha_text_buf)
            local prize = ffi.string(captcha_prize_buf)
            if #word > 0 and #prize > 0 then
                local decoded_word = u8:decode(word)
                local decoded_prize = u8:decode(prize)
                
                active_captcha.word = decoded_word
                active_captcha.prize = decoded_prize
                active_captcha.active = true

                sampSendChat(string.format("/fam Внимание семья появилась новая капча \"%s\" , приз: %s", decoded_word, decoded_prize))
                
                imgui.StrCopy(captcha_text_buf, "")
                imgui.StrCopy(captcha_prize_buf, "")
                captcha_win_state[0] = false
            end
        end
        imgui.SameLine()
        if imgui.Button(u8"Отмена", imgui.ImVec2(-1, 32)) then captcha_win_state[0] = false end
        imgui.End()
    end
end)

-- Главное Окно
imgui.OnFrame(function() return win_state[0] and is_authorized end, function(player)
    imgui.SetNextWindowSize(imgui.ImVec2(TARGET_WIDTH, TARGET_HEIGHT), imgui.Cond.Always)
    if imgui.Begin(u8"ARZMARKET / Family Helper", win_state, imgui.WindowFlags.NoCollapse + imgui.WindowFlags.NoResize) then
        
        imgui.BeginChild("LeftMenu", imgui.ImVec2(170, 0), true)
        if imgui.Button(u8"Основное", imgui.ImVec2(-1, 35)) then active_tab = 1 end
        imgui.Spacing()
        if imgui.Button(u8"Команды фамы", imgui.ImVec2(-1, 35)) then active_tab = 2 end
        imgui.Spacing()
        if imgui.Button(u8"Настройки", imgui.ImVec2(-1, 35)) then active_tab = 3 end
        imgui.Spacing()
        if imgui.Button(u8"Заметки", imgui.ImVec2(-1, 35)) then active_tab = 4 end
        imgui.EndChild()

        imgui.SameLine()
        imgui.BeginChild("MainContent", imgui.ImVec2(0, 0), true)

        if active_tab == 1 then
            imgui.TextColored(imgui.ImVec4(0.85, 0.85, 0.90, 1.0), u8"Основная информация")
            imgui.Separator()
            imgui.Spacing()
            imgui.Text(u8"Название скрипта:")
            imgui.TextColored(imgui.ImVec4(0.70, 0.70, 0.75, 1.0), u8"Family Helper v1.0")
            imgui.Spacing()
            imgui.Text(u8"Семья:")
            imgui.TextColored(imgui.ImVec4(0.9, 0.9, 0.9, 1.0), u8"destruction")

        elseif active_tab == 2 then
            imgui.Text(u8"Управление семьей:")
            imgui.Separator()
            imgui.Spacing()
            imgui.PushItemWidth(180)
            imgui.InputText(u8"ID игрока", input_id, 16)
            imgui.PopItemWidth()
            imgui.Spacing()
            if imgui.Button(u8"Создать капчу (/captcha)", imgui.ImVec2(220, 30)) then toggle_captcha_window() end
            imgui.Spacing()
            if imgui.Button(u8"Принять (/faminvite)", imgui.ImVec2(220, 30)) then
                local id = ffi.string(input_id)
                if #id > 0 then sampSendChat("/faminvite " + id) end
            end
            imgui.Spacing()
            if imgui.Button(u8"Выгнать (/famuninvite)", imgui.ImVec2(220, 30)) then
                local id = ffi.string(input_id)
                if #id > 0 then sampSendChat("/famuninvite " + id) end
            end

        elseif active_tab == 3 then
            imgui.Text(u8"Настройки скрипта:")
            imgui.Separator()
            imgui.Spacing()
            if imgui.Checkbox(u8"Автопринятие", cfg_autoinvite) then save_config() end
            imgui.Spacing()
            if imgui.Checkbox(u8"Уведомления в чат", cfg_notifications) then save_config() end

        elseif main_ini and active_tab == 4 then
            imgui.Text(u8"Заметки семьи:")
            imgui.Separator()
            if imgui.InputTextMultiline("##notes", notes_buf, 4096, imgui.ImVec2(-1, -1)) then
                save_notes_to_file(ffi.string(notes_buf))
            end
        end

        imgui.EndChild()
        imgui.End()
    end
end)
