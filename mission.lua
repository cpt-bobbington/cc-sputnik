-- mission.lua : Sputnik 10-min loop, telemetry, and remote override
local TELE_PROTO = "sputnik_telemetry"
local CMD_PROTO  = "sputnik_cmd"
local LEG_SEC    = 300 -- 5 min out, 5 min return
local TICK_SEC   = 2

local OWNER_IDS  = { [12] = true } -- Replace with your Pocket/Base PC IDs
local DOOR_SIDE  = "left"
local O2_SIDE    = "right"
local BAY_SIDE   = "top"
local DOCK_SIDE  = "back"

local modem = peripheral.find("modem", function(_, m) return m.isWireless() end)
  or peripheral.find("modem")
assert(modem, "Attach a Wireless or Ender Modem!")
rednet.open(peripheral.getName(modem))

local sputnik = peripheral.find("sputnik")

local state = {
  phase = "PRELAUNCH",
  eta_sec = 0,
  cargo = "empty",
  dock = "none",
  o2 = true,
  bay_open = false,
  override = nil,
  last_error = nil,
}

local function setMode(mode)
  if sputnik and sputnik.setMode then
    local ok, err = pcall(sputnik.setMode, mode)
    if not ok then state.last_error = tostring(err) end
  end
end

local function broadcast(kind)
  rednet.broadcast({
    kind = kind or "telemetry",
    id = os.getComputerID(),
    label = os.getComputerLabel() or "sputnik",
    phase = state.phase,
    eta_sec = state.eta_sec,
    cargo = state.cargo,
    dock = state.dock,
    o2 = state.o2,
    bay_open = state.bay_open,
    override = state.override,
    last_error = state.last_error,
  }, TELE_PROTO)
end

local function runLeg(phaseName, mode, duration)
  state.phase = phaseName
  state.override = nil
  setMode(mode)
  local start = os.clock()
  while true do
    if state.override == "ABORT" or state.override == "LOCKDOWN" then
      return false
    end
    if state.override == "SPACE_HOLD" then
      state.phase = "SPACE_HOLD"
      setMode("ORBIT")
      broadcast("override")
      return false
    end
    if state.override == "RETURN_BASE" and phaseName ~= "TO_EARTH" then
      state.phase = "TO_EARTH"
      setMode("RETURN")
      start = os.clock()
      duration = LEG_SEC
      state.override = nil
    end
    local rem = math.max(0, math.ceil(duration - (os.clock() - start)))
    state.eta_sec = rem
    broadcast("telemetry")
    if rem == 0 then return true end
    sleep(TICK_SEC)
  end
end

local function missionLoop()
  if not runLeg("TO_MOON", "TRANSIT_OUT", LEG_SEC) then return end

  state.phase = "COLLECTING"
  state.eta_sec = 10
  setMode("LAND")
  broadcast("telemetry")
  sleep(10)
  state.cargo = "moon_samples"

  if not runLeg("TO_EARTH", "RETURN", LEG_SEC) then return end

  state.phase = "LANDED"
  state.eta_sec = 0
  setMode("IDLE")
  broadcast("telemetry")
end

local function commandLoop()
  while true do
    local sender, msg = rednet.receive(CMD_PROTO)
    if OWNER_IDS[sender] and type(msg) == "table" and type(msg.cmd) == "string" then
      local cmd = msg.cmd
      state.override = cmd
      if cmd == "ABORT" then
        setMode("IDLE")
        state.phase = "ABORTED"
      elseif cmd == "SPACE_HOLD" then
        setMode("ORBIT")
        state.phase = "SPACE_HOLD"
      elseif cmd == "RETURN_BASE" then
        setMode("RETURN")
        state.phase = "TO_EARTH"
      elseif cmd == "LOCKDOWN" then
        setMode("IDLE")
        redstone.setOutput(DOOR_SIDE, true)
        redstone.setOutput(O2_SIDE, false)
        state.o2 = false
        state.phase = "LOCKDOWN"
      elseif cmd == "RESET_SHIP" then
        redstone.setOutput(DOOR_SIDE, false)
        redstone.setOutput(O2_SIDE, true)
        state.o2 = true
        state.override = nil
      elseif cmd == "OPEN_BAY" then
        redstone.setOutput(BAY_SIDE, true)
        state.bay_open = true
      elseif cmd == "CLOSE_BAY" then
        redstone.setOutput(BAY_SIDE, false)
        state.bay_open = false
      elseif cmd == "DOCK_ON" then
        redstone.setOutput(DOCK_SIDE, true)
        state.dock = msg.station or "space_base"
      elseif cmd == "DOCK_OFF" then
        redstone.setOutput(DOCK_SIDE, false)
        state.dock = "none"
      end
      broadcast("override")
    elseif msg == "status" then
      broadcast("status")
    end
  end
end

parallel.waitForAny(missionLoop, commandLoop)
