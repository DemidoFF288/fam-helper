script_name("Family Helper CEF")
script_author("Gemini")

local ffi = require 'ffi'
local imgui = require 'imgui'
local sampev = require 'samp.events'
local inicfg = require 'inicfg'
local encoding = require 'encoding'
encoding.default = 'CP1251'
local u8 = encoding.UTF8
local dlstatus = require('moonloader').download_status

-- Настройки системы автообновления
local CURRENT_VERSION = "1.0.1"
local VERSION_URL = "https://raw.githubusercontent.com/DemidoFF288/fam-helper/main/version.json"

-- Состояние интерфейса (открытие/закрытие окон)
local main_window_state = imgui.ImBool(false)
local selected_tab = 1

-- Функция проверки обновлений
function check_updates()
    local temp_path = getWorkingDirectory() .. "\\version_temp.json"
    downloadUrlToFile(VERSION_URL, temp_path, function(id, status)
        if status == dlstatus.STATUS_DOWNLOAD_COMPLETE then
            local f = io.open(temp_path, 'r')
            if f then
                local content = f:read('*a')
                f:close()
                os.remove(temp_path)
                
                local success, data = pcall(decodeJson, content)
                if success and data and data.version then
                    if data.version ~= CURRENT_VERSION then
                        sampAddChatMessage(string.format("{A0A0A0}[FamHelper]{FFFFFF} Найдено обновление (%s). Скачивание...", data.version), 0xFFFFFF)
                        downloadUrlToFile(data.download_url, thisScript().path, function(id3, status3)
                            if status3 == dlstatus.STATUS_DOWNLOAD_COMPLETE then
                                sampAddChatMessage("{A0A0A0}[FamHelper]{FFFFFF} Обновление загружено! Перезагрузка...", 0xFFFFFF)
                                thisScript():reload()
                            end
                        end)
                    end
                end
            end
        end
    end)
end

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
        local content = file:read('*all')
        file:close()
        return content
    end
    return ""
end

local function save_notes(text)
    local file = io.open(getWorkingDirectory() .. '/config/family_notes.txt', 'w')
    if file then
        file:write(text)
        file:close()
    end
end

local notes_text = imgui.ImBuffer(load_notes(), 2048)

-- Отрисовка ImGui интерфейса
imgui.OnFrame(function() return main_window_state.v end, function(player)
    imgui.SetNextWindowSize(imgui.ImVec2(600, 400), imgui.Cond.FirstUseEver)
    imgui.Begin(u8"ARZMARKET / Family Helper", main_window_state, imgui.WindowFlags.NoResize)
    
    -- Левая панель с кнопками вкладок
    imgui.BeginChild("Tabs", imgui.ImVec2(150, 0), true)
    if imgui.Button(u8"Основное", imgui.ImVec2(-1, 35)) then selected_tab = 1 end
    if imgui.Button(u8"Команды фамы", imgui.ImVec2(-1, 35)) then selected_tab = 2 end
    if imgui.Button(u8"Настройки", imgui.ImVec2(-1, 35)) then selected_tab = 3 end
    if imgui.Button(u8"Заметки", imgui.ImVec2(-1, 35)) then selected_tab = 4 end
    imgui.EndChild()

    imgui.SameLine()

    -- Правая панель с содержимым вкладок
    imgui.BeginChild("Content", imgui.ImVec2(0, 0), true)
    
    if selected_tab == 1 then
        imgui.Text(u8"Основная информация")
        imgui.Separator()
        imgui.Text(u8"Название скрипта: Family Helper v1.0.1")
        imgui.Text(u8"Семья: destruction")
    elseif selected_tab == 2 then
        imgui.Text(u8"Полезные команды семьи")
        imgui.Separator()
        imgui.Text(u8"/famhelp - Открыть главное меню")
        imgui.Text(u8"/checkup - Проверить обновления вручную")
    elseif selected_tab == 3 then
        imgui.Text(u8"Настройки скрипта")
        imgui.Separator()
        
        local autoinvite_status = imgui.ImBool(main_ini.settings.autoinvite)
        if imgui.Checkbox(u8"Автопринятие в семью", autoinvite_status) then
            main_ini.settings.autoinvite = autoinvite_status.v
            inicfg.save(main_ini, 'family_helper.ini')
        end

        local notif_status = imgui.ImBool(main_ini.settings.notifications)
        if imgui.Checkbox(u8"Уведомления в чат", notif_status) then
            main_ini.settings.notifications = notif_status.v
            inicfg.save(main_ini, 'family_helper.ini')
        end
    elseif selected_tab == 4 then
        imgui.Text(u8"Личные заметки")
        imgui.Separator()
        imgui.InputTextMultiline("##notes", notes_text, imgui.ImVec2(-1, 250))
        if imgui.Button(u8"Сохранить заметки") then
            save_notes(notes_text.v)
            sampAddChatMessage("{A0A0A0}[FamHelper]{FFFFFF} Заметки успешно сохранены!", 0xFFFFFF)
        end
    end
    
    imgui.EndChild()
    imgui.End()
end)

function main()
    if not isSampLoaded() or not isSampfuncsLoaded() then return end
    while not isSampAvailable() do wait(100) end

    -- Запуск проверки обновлений в фоне
    lua_thread.create(check_updates)

    -- Регистрация игровых команд
    sampRegisterChatCommand('famhelp', function()
        main_window_state.v = not main_window_state.v
    end)

    sampRegisterChatCommand('checkup', function()
        sampAddChatMessage("{A0A0A0}[FamHelper]{FFFFFF} Проверка обновлений...", 0xFFFFFF)
        lua_thread.create(check_updates)
    end)

    while true do
        wait(0)
    end
end
