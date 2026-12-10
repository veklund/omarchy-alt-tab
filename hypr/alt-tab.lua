-- macOS-style Alt+Tab (io.github.veklund.alt-tab shell plugin): hold Alt and tap Tab to
-- step through windows with previews; releasing Alt switches, Escape cancels.
local ALT_KEYS = { [64] = true, [108] = true } -- xkb keycodes for Alt_L / Alt_R
local ESCAPE = 9

if _G.veklund_alt_tab then _G.veklund_alt_tab.sub:remove() end

local state = { open = false }

local function send(cmd)
  hl.exec_cmd("omarchy-shell -q veklund-alt-tab " .. cmd)
end

hl.unbind("ALT + TAB")
hl.unbind("ALT + SHIFT + TAB")
hl.bind("ALT + TAB", function() state.open = true; send("next") end, { description = "App switcher" })
hl.bind("ALT + SHIFT + TAB", function() state.open = true; send("prev") end, { description = "App switcher (back)" })

local sub = hl.on("input.keyboard.key", function(key, _, pressed)
  pressed = pressed == 1 or pressed == true
  if not state.open then return end
  if ALT_KEYS[key] and not pressed then
    state.open = false
    send("commit")
  elseif key == ESCAPE and pressed then
    state.open = false
    send("cancel")
  end
end)

_G.veklund_alt_tab = { sub = sub }
