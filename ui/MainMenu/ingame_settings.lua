#version 2
DL_LABEL = "ingame_settings"  -- crash breadcrumbs (lib/DeleteLog.lua)
#include "../../lib/DeleteLog.lua"
#include "script/include/player.lua"
#include "menu_main.lua"

-- (v2) UI only: client
function client.init()

    init_config()
	Init_Settings()
	init_update_log()

    ShowSettings = false

end

function client.tick()
    if PauseMenuButton("MorsLonga Settings") then
        ShowSettings = true
    end
end

function client.draw()

    if not Menu_Initialized then
		Init_Main_Menu()
		return
	end

    UiTranslate(UiCenter() * 0.5, UiMiddle() * 0.1)

    if ShowSettings then
        UiMakeInteractive()
        Select_Menu_Item(Menu_Items.options)

        UiAlign("left top")
        if draw_menu_item_options(UiWidth() * 0.5, UiHeight() * 0.9) then
            ShowSettings = false
        end
    end

end

-- (2027-01-01) a quick load turns Settings / config into empty tables: make them again (lib/Settings.lua)
function client.handleCommand(cmd) RestoreAfterQuickload(cmd) end
