-- A button in the Escape menu, below Settings, and the pages behind it. Shared by all mods in the pack.
-- It copies the game's own menu buttons, so it looks like the rest of the menu.
-- Widget handling adapted from "MISERY Mod Hub" by SkillerDankOP (MIT, see LICENSE-ThirdParty.txt).
local Menu = { label = "Mod", tag = "Mod" }   -- each mod sets its own before the first tick

local MENU_CLASS, START_PAGE, BUTTON_CLASS = "BP_InGameMenu_C", "BP_InGameStartMenu", "BP_MenuButton_C"
local CLICK = "/Game/SurvivalGameKitV2/Blueprints/Widgets/BP_MenuButton.BP_MenuButton_C:BndEvt__RootButton_K2Node_ComponentBoundEvent_0_OnButtonClickedEvent__DelegateSignature"
local COLLAPSED, CLICK_THROUGH = 1, 4
local PAGE_ROWS, FIT_LETTERS = 6, 15

local state = { hooked = false, clicks = {}, searchedAt = -100, tries = 0 }
local onOpen

local function try(fn, ...)
    local ok, result = pcall(fn, ...)
    if ok then return result end
end
local function valid(object)
    return object ~= nil and try(function() return object:IsValid() end) == true
end
local function className(object)
    return valid(object) and try(function() return object:GetClass():GetFName():ToString() end) or ""
end
local function nameOf(object)
    return valid(object) and try(function() return object:GetFName():ToString() end) or ""
end
local function rootOf(widget)
    local root = try(function() return widget.WidgetTree.RootWidget end)
    return valid(root) and root or nil
end
local function children(widget)
    local list = {}
    local count = try(function() return widget:GetChildrenCount() end)
    for index = 0, (type(count) == "number" and count or 0) - 1 do
        local child = try(function() return widget:GetChildAt(index) end)
        if valid(child) then list[#list + 1] = child end
    end
    return list
end
local function firstButton(root)
    local pending, visited = { root }, 0
    while #pending > 0 and visited < 600 do
        local widget = table.remove(pending, 1)
        visited = visited + 1
        if className(widget) == BUTTON_CLASS then return widget end
        for _, child in ipairs(children(widget)) do pending[#pending + 1] = child end
    end
end
local function make(class)
    local object = StaticFindObject("/Script/UMG." .. class)
    if not valid(object) then return nil end
    local widget = StaticConstructObject(object, state.menu, 0, 0, 0, nil, false, false, nil)
    return valid(widget) and widget or nil
end
local function setText(block, text)
    if valid(block) then pcall(function() block:SetText(FText(text)) end) end
end
local function labelOf(button)
    return try(function() return button.Text:GetText():ToString() end) or try(function() return button.ButtonText:ToString() end) or ""
end

-- How a row sits in the list, kept as plain numbers because the slot dies when the row is taken out.
local function readSlot(widget)
    local slot = try(function() return widget.Slot end)
    if not valid(slot) then return {} end
    return {
        padding = try(function() local p = slot.Padding return { Left = p.Left + 0, Top = p.Top + 0, Right = p.Right + 0, Bottom = p.Bottom + 0 } end),
        size = try(function() local s = slot.Size return { Value = s.Value + 0, SizeRule = s.SizeRule + 0 } end),
        across = try(function() return slot.HorizontalAlignment + 0 end),
        down = try(function() return slot.VerticalAlignment + 0 end),
    }
end
local function addRow(list, widget, look)
    local slot = try(function() return list:AddChildToVerticalBox(widget) end)
    if not valid(slot) then return false end
    if look.padding then pcall(function() slot:SetPadding(look.padding) end) end
    if look.size then pcall(function() slot:SetSize(look.size) end) end
    if look.across then pcall(function() slot:SetHorizontalAlignment(look.across) end) end
    if look.down then pcall(function() slot:SetVerticalAlignment(look.down) end) end
    return true
end

local function createButton(label)
    local anchor = state.anchor
    local class = try(function() return anchor:GetClass() end)
    local library = StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary")
    local owner = try(function() return state.menu:GetOwningPlayer() end)
    if not valid(class) or not valid(library) then return nil end
    local button = try(function() return library:Create(state.menu, class, valid(owner) and owner or nil) end)
    if not valid(button) then return nil end
    if state.upper then label = label:upper() end
    pcall(function() button.ButtonText = FText(label) end)
    pcall(function() button.ButtonStyle = anchor.ButtonStyle end)
    pcall(function() button.TextFont = anchor.TextFont end)
    pcall(function() button.TextColor = anchor.TextColor end)
    pcall(function() button.NormalStyle = anchor.NormalStyle end)
    pcall(function() button.RootButton:SetStyle(anchor.RootButton.WidgetStyle) end)
    pcall(function() button.Text:SetFont(anchor.Text.Font) end)
    if #label > FIT_LETTERS then   -- the buttons are narrow, so long labels get smaller letters
        pcall(function()
            local font = button.Text.Font
            font.Size = math.max(9, math.floor(font.Size * FIT_LETTERS / #label))
            button.Text:SetFont(font)
        end)
    end
    pcall(function() button.Text:SetColorAndOpacity(anchor.Text.ColorAndOpacity) end)
    setText(try(function() return button.Text end), label)
    return button
end

-- A menu row can be the button itself or a box of fixed size around it.
local function wrapLikeRow(button)
    local row = state.anchorRow
    if className(row) ~= "SizeBox" then return button end
    local box = make("SizeBox")
    if not box then return button end
    if try(function() return row.bOverride_WidthOverride end) then pcall(function() box:SetWidthOverride(row.WidthOverride) end) end
    if try(function() return row.bOverride_HeightOverride end) then pcall(function() box:SetHeightOverride(row.HeightOverride) end) end
    pcall(function() box:SetContent(button) end)
    return box
end

local function textBlock(text, scale)
    local block = make("TextBlock")
    if not block then return nil end
    local source = try(function() return state.anchor.Text end)
    if valid(source) then
        pcall(function() block:SetFont(source.Font) end)
        pcall(function()
            local font = block.Font
            font.Size = math.max(14, math.floor(font.Size * scale))
            block:SetFont(font)
        end)
        pcall(function() block:SetJustification(source.Justification) end)
    end
    pcall(function() block:SetColorAndOpacity({ SpecifiedColor = { R = 0.85, G = 0.82, B = 0.74, A = 1 }, ColorUseRule = 0 }) end)
    pcall(function() block:SetAutoWrapText(true) end)
    setText(block, text)
    return block
end

local function allButtons(root)
    local pending, visited, found = { root }, 0, {}
    while #pending > 0 and visited < 900 do
        local widget = table.remove(pending, 1)
        visited = visited + 1
        if className(widget) == BUTTON_CLASS then found[#found + 1] = widget end
        for _, child in ipairs(children(widget)) do pending[#pending + 1] = child end
    end
    return found
end

-- Finds the Settings button, the list it sits in, and its row in that list.
-- Without one (another language with other names), the list with the most buttons, last button.
local function findSpot(menu)
    local page = try(function() return menu[START_PAGE] end)
    local root = valid(page) and rootOf(page)
    if not root then return nil, "the menu page was not found" end
    local buttons = allButtons(root)
    if #buttons == 0 then return nil, "no buttons in the menu" end
    local function listOf(button)
        local row = button
        while valid(row) do
            local parent = try(function() return row:GetParent() end)
            if not valid(parent) then return nil end
            if className(parent) == "VerticalBox" then return parent, row end
            row = parent
        end
    end
    local lists = {}
    for _, button in ipairs(buttons) do
        local list, row = listOf(button)
        if list then
            if (nameOf(button) .. " " .. labelOf(button)):lower():find("setting", 1, true) then return page, list, row, button end
            local key = list:GetAddress()
            lists[key] = lists[key] or { count = 0 }
            local entry = lists[key]
            entry.count, entry.list, entry.row, entry.button = entry.count + 1, list, row, button
        end
    end
    local best
    for _, entry in pairs(lists) do if not best or entry.count > best.count then best = entry end end
    if not best then return nil, "the buttons are not in a list" end
    return page, best.list, best.row, best.button
end

-- Boxes of fixed height around the list may grow, so an extra row fits.
local function letGrow(list)
    local box = list
    while valid(box) do
        if className(box) == "SizeBox" and try(function() return box.bOverride_HeightOverride end) then
            local height = try(function() return box.HeightOverride + 0 end)
            if height then
                pcall(function() box:ClearHeightOverride() end)
                pcall(function() box:SetMinDesiredHeight(height) end)
            end
        end
        box = try(function() return box:GetParent() end)
    end
end

local function hookClicks()
    if state.hooked then return end
    local ok, problem = pcall(RegisterHook, CLICK, function(context)
        local button = try(function() return context:get() end)
        if valid(button) then state.clicks[#state.clicks + 1] = button:GetAddress() end
    end)
    state.hooked = ok
    if not ok and not state.hookProblem then
        state.hookProblem = true
        print("[" .. Menu.tag .. "] menu clicks unavailable: " .. tostring(problem) .. "\n")
    end
end

local function attach(menu)
    state.menu = menu
    state.page, state.list, state.button, state.panel, state.open = nil, nil, nil, nil, nil
    local page, list, row, anchor = findSpot(menu)
    if not page then return false, list end
    state.anchorRow, state.anchor = row, anchor
    local rows, after = children(list), nil
    for index, other in ipairs(rows) do if other:GetAddress() == row:GetAddress() then after = index end end
    if not after then return false, "the Settings row was not found" end
    local label = labelOf(state.anchor)
    state.upper = label ~= "" and label == label:upper()
    state.rowLook = readSlot(row)

    local button = createButton(Menu.label)
    if not button or not addRow(list, wrapLikeRow(button), state.rowLook) then return false, "the button could not be added" end
    for index = after + 1, #rows do   -- new rows land at the end, so move the later ones below ours
        local look = readSlot(rows[index])
        if try(function() return list:RemoveChild(rows[index]) end) then addRow(list, rows[index], look) end
    end
    local panel = make("VerticalBox")
    if not panel or not addRow(list, panel, { padding = { Left = 0, Top = 0, Right = 0, Bottom = 0 }, across = 0, down = 0 }) then return false, "the page could not be added" end
    pcall(function() panel:SetVisibility(COLLAPSED) end)
    state.page, state.list, state.button, state.panel = page, list, button:GetAddress(), panel
    state.buttonWidget = button
    letGrow(list)
    hookClicks()
    return true
end

local function draw()
    local open = state.open
    local content = open.screen()
    -- Same buttons as before: keep them, so the page doesn't flicker when only the numbers change.
    local labels = { content.title, tostring(open.pageNumber) }
    for _, entry in ipairs(content.buttons) do labels[#labels + 1] = entry[1] end
    local look = table.concat(labels, "\n")
    if open.look == look and open.screen == open.drawn then
        for address, index in pairs(open.places) do open.actions[address] = content.buttons[index][2] end
        return setText(open.textBlock, content.text())
    end
    open.look, open.drawn, open.places = look, open.screen, {}
    pcall(function() state.panel:ClearChildren() end)
    open.actions, open.kept = {}, {}
    local gap = { padding = { Left = 0, Top = 0, Right = 0, Bottom = 14 }, across = 0, down = 0 }
    open.titleBlock, open.textBlock = textBlock(content.title, 1), textBlock(content.text(), 0.62)
    if open.titleBlock then addRow(state.panel, open.titleBlock, gap) end
    if open.textBlock then addRow(state.panel, open.textBlock, gap) end
    open.shownText = nil

    local buttons = content.buttons
    local pages = math.max(1, math.ceil(#buttons / PAGE_ROWS))
    open.pageNumber = math.min(open.pageNumber, pages)
    local shown = {}
    for index = (open.pageNumber - 1) * PAGE_ROWS + 1, math.min(#buttons, open.pageNumber * PAGE_ROWS) do shown[#shown + 1] = { buttons[index][1], buttons[index][2], index } end
    if pages > 1 then
        shown[#shown + 1] = { string.format("More (%d of %d)", open.pageNumber, pages), function() open.pageNumber = open.pageNumber % pages + 1 end }
    end
    shown[#shown + 1] = { "Back", content.back or Menu.close }
    for _, entry in ipairs(shown) do
        local button = createButton(entry[1])
        if button then
            open.actions[button:GetAddress()] = entry[2]
            if entry[3] then open.places[button:GetAddress()] = entry[3] end
            open.kept[#open.kept + 1] = button
            addRow(state.panel, wrapLikeRow(button), state.rowLook)
        end
    end
end

-- Goes to a page: a function that returns { title, text = function, buttons = { { label, run } }, back }
function Menu.show(screen)
    if not state.open then return end
    state.open.screen, state.open.pageNumber = screen, 1
    state.open.dirty = true
end
function Menu.redraw() if state.open then state.open.dirty = true end end
function Menu.isOpen() return state.open ~= nil end

local function openPage()
    local hidden = {}
    for _, child in ipairs(children(state.list)) do
        if child:GetAddress() ~= state.panel:GetAddress() then
            hidden[#hidden + 1] = { widget = child, visibility = try(function() return child:GetVisibility() end) or 0 }
            pcall(function() child:SetVisibility(COLLAPSED) end)
        end
    end
    state.open = { hidden = hidden, pageNumber = 1, dirty = true }
    pcall(function() state.panel:SetVisibility(CLICK_THROUGH) end)
    state.open.screen = onOpen()
end

function Menu.close()
    local open = state.open
    if not open then return end
    state.open = nil
    if valid(state.panel) then
        pcall(function() state.panel:SetVisibility(COLLAPSED) end)
        pcall(function() state.panel:ClearChildren() end)
    end
    for _, entry in ipairs(open.hidden) do
        if valid(entry.widget) then pcall(function() entry.widget:SetVisibility(entry.visibility) end) end
    end
end

function Menu.forget()
    state.menu, state.page, state.list, state.button, state.panel, state.open, state.tries = nil, nil, nil, nil, nil, nil, 0
end

local function onScreen(menu) return try(function() return menu:IsInViewport() end) == true end

local function findMenu(controller)
    local now = os.clock()
    -- The mouse pointer shows while a menu is open, so look often only then.
    local pointer = valid(controller) and try(function() return controller.bShowMouseCursor end)
    if now - state.searchedAt < (pointer == true and 0.3 or 1) then return end
    state.searchedAt = now
    for _, menu in ipairs(FindAllOf(MENU_CLASS) or {}) do
        if valid(menu) and not (try(function() return menu:GetFullName() end) or "Default__"):find("Default__", 1, true) and onScreen(menu) then return menu end
    end
end

-- Call this often. start() must return the first page. Returns a text when the button can't be added.
function Menu.tick(controller, start)
    onOpen = start
    local clicks = state.clicks
    state.clicks = {}
    if not valid(state.menu) or not onScreen(state.menu) then
        if state.open then
            if valid(state.menu) then Menu.close() else state.open = nil end
        end
        local menu = findMenu(controller)
        if not menu then return end
        if not valid(state.menu) or menu:GetAddress() ~= state.menu:GetAddress() or not valid(state.buttonWidget) then
            if state.tries >= 5 then return end
            local ok, problem = attach(menu)
            if not ok then
                state.menu, state.tries = nil, state.tries + 1
                print("[" .. Menu.tag .. "] no menu button: " .. tostring(problem) .. "\n")
                if state.tries == 5 then return tostring(problem) end
                return
            end
            state.tries = 0
        end
    end
    if not state.button or not valid(state.panel) then return end
    if not state.hooked then hookClicks() end
    if state.open and try(function() return state.page:IsVisible() end) == false then return Menu.close() end
    for _, address in ipairs(clicks) do
        if not state.open then
            if address == state.button then openPage() end
        else
            local run = state.open.actions and state.open.actions[address]
            if run then
                run()
                if state.open then state.open.dirty = true end
                break
            end
        end
    end
    local open = state.open
    if not open then return end
    if open.dirty then
        open.dirty = false
        draw()
        open.textAt = os.clock()
    elseif os.clock() - open.textAt >= 0.5 then
        open.textAt = os.clock()
        local text = open.screen().text()
        if text ~= open.shownText then
            open.shownText = text
            setText(open.textBlock, text)
        end
    end
end

return Menu
