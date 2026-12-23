SunDir = Vec(0, 0, 0)



function ManageEnvLerping()

    local phaseIndex = FindTableItemByValue(DayPhasesTable, 'name', GetDayPhase()) -- Find the index of the current phase of day.
    local nextPhaseIndex = GetTableNextIndex(DayPhasesTable, phaseIndex) -- Index of the next phase of day.

    local dayPhase1 = DayPhasesTable[phaseIndex] -- Base env.
    local dayPhase2 = DayPhasesTable[nextPhaseIndex] -- Lerp target env.


    -- Convert phase time range to lerp fraction.
    local range = GetHourDistance(dayPhase1.startH, dayPhase2.startH) -- Total number of hours.
    local hoursCompleted = GetHourDistance(dayPhase1.startH, HoursMod()) -- Current Hours within range.
    local fraction = (gtZero(hoursCompleted)) / range

    LerpENVs(dayPhase1.env, dayPhase2.env, fraction)   -- (2026-11-29) no copies needed (LerpENVs)


    SunDir[1] =  2 * math.cos(math.pi * ((Hours)/12) + ((-6 * math.pi)/12))
    SunDir[2] = -2 * math.cos(math.pi * ((Hours)/12))
    -- SunDir[3] = -GetTime()
    SunDir[3] = 0
    SetEnvironmentProperty('sunDir', SunDir[1], SunDir[2], SunDir[3])


    -- if InputPressed('l') then PrintEnv() end


    -- Override sun brightness
    if GetBool("savegame.mod.config.daynight.override_sun_brightness") then
        local sun_brightness = GetFloat("savegame.mod.config.daynight.sun_brightness")
        SetEnvironmentProperty('sunBrightness', sun_brightness)
    end

       -- DebugWatch('fraction', fraction)
    -- DebugWatch('Hour of day', HoursMod())
--    DebugWatch('dayPhase1.startH', dayPhase1.startH)
--    DebugWatch('dayPhase2.startH', dayPhase2.startH)


end


-- Get current environment properties and format it as a lua table, printed to the console.
function PrintEnv()

    for name, header in pairs(MenuItems) do

        print(name .. ' = {')

        for index, prop in pairs(header) do

            print('    ' .. index .. ' = {')

            local args = {GetEnvironmentProperty(index)}

            for i, val in ipairs(args) do

                if type(val) == 'string' then
                    val = '"' .. val .. '"'
                end

                print('        ' .. tostring(val) .. ',')

            end

            print('    },')

        end

        print('},')

    end

end

-- (2026-11-29, performance) the phase templates are no longer deep-copied every tick (~100 new tables): the blended
-- values go into reused tables (EnvScratch), the second template is only read.
-- (2026-11-29, MP, user) Night vision is no longer applied here. The server's environment is everyone's, and it read
-- the host's night-vision state: the host's goggles brightened the world for all players, a client's did nothing
-- but the overlay. Each player's night vision is now post-processing on their own machine (weapons/guns/Thermals.lua
-- NightVision_Tick); the colour balance / saturation resets that were here every tick are gone with it (on the host
-- they would undo the host's own night vision).
EnvScratch = {}
function LerpENVs(env_template1, env_template2, fraction)

    local t = smoothstep(fraction, 0.5, 1)

    for key, header in pairs(env_template1) do -- header = env categories.
        for name, src in pairs(header) do -- src = specific env table (not modified)

            local p2env = env_template2[key][name]
            local env = EnvScratch[name]
            if not env then
                env = {}
                EnvScratch[name] = env
            end

            for i = 1, 4 do
                local v = src[i]
                if type(v) == 'number' then
                    if name == 'sunbrightness' then
                        v = 2
                    else
                        v = lerp(v, p2env[i], t)
                    end
                end
                env[i] = v
            end

            SetEnvironmentProperty(name, env[1], env[2], env[3], env[4])
        end
    end

    -- SetEnvironmentProperty('skyboxrot', GetTime())

end


function smoothstep(x, edge1, edge2)

    local t = clamp((x - edge1) / (edge2 - edge1), 0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);

end