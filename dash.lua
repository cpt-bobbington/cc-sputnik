-- dash.lua : Advanced Computer / Monitor / Pocket PC telemetry viewer
local TELE_PROTO = "sputnik_telemetry"

local modem = peripheral.find("modem", function(_, m) return m.isWireless() end)
  or peripheral.find("modem")
assert(modem, "Attach a Wireless or Ender Modem!")
rednet.open(peripheral.getName(modem))
target.clear()
target.setCursorPos(1, 1)
target.write("Waiting for sputnik_telemetry...")


local target = peripheral.find("monitor") or term
if target.setTextScale then
  pcall(target.setTextScale, 0.5)
end

local function draw(pkt, age)
  local isColor = target.isColor and target.isColor()
  if isColor then target.setBackgroundColor(colors.black) end
  target.clear()
  target.setCursorPos(1, 1)

  local function put(row, label, val, col)
    target.setCursorPos(1, row)
    if isColor then target.setTextColor(colors.lightGray) end
    target.write(label)
    if isColor then target.setTextColor(col or colors.white) end
    target.write(tostring(val))
  end

  local phaseCol = colors.lime
  if tostring(pkt.phase):find("LOCKDOWN") or tostring(pkt.phase):find("ABORT") then
    phaseCol = colors.red
  elseif tostring(pkt.phase):find("HOLD") or pkt.phase == "COLLECTING" then
    phaseCol = colors.yellow
  end

  put(1, "SPUTNIK #", tostring(pkt.id) .. " (" .. tostring(pkt.label) .. ")", colors.cyan)
  put(2, "Phase  : ", pkt.phase, phaseCol)
  put(3, "ETA    : ", tostring(pkt.eta_sec) .. "s")
  put(4, "Cargo  : ", pkt.cargo)
  put(5, "Dock   : ", pkt.dock)
  put(6, "O2     : ", pkt.o2 and "ON" or "OFF", pkt.o2 and colors.lime or colors.red)
  put(7, "Bay    : ", pkt.bay_open and "OPEN" or "SEALED")
  put(8, "Age    : ", string.format("%.1fs", age))
  if pkt.last_error then
    put(9, "ERR    : ", pkt.last_error, colors.orange)
  end
end

rednet.broadcast("status", TELE_PROTO)

local latest, seen = nil, os.clock()
local function rx()
  while true do
    local _, msg = rednet.receive(TELE_PROTO)
    if type(msg) == "table" and msg.phase then
      latest, seen = msg, os.clock()
      draw(latest, 0)
    end
  end
end

local function ticker()
  while true do
    if latest then draw(latest, os.clock() - seen) end
    sleep(1)
  end
end

parallel.waitForAny(rx, ticker)
