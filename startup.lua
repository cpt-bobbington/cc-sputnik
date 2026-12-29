-- startup.lua : Anti-tamper boot for Advanced Computer
os.pullEvent = os.pullEventRaw

if fs.exists("mission.lua") then
  shell.run("mission.lua")
else
  print("Missing mission.lua")
end
