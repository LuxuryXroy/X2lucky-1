-- ================================================================
--          KAITUN X2 LUCKY  —  Blox Fruits
--          UI: Fluent Style | Tab: Wd Here
--          Features: X2 Nhân Phẩm | Frezee Trade | Accept
-- ================================================================

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local TweenService      = game:GetService("TweenService")
local UserInputService  = game:GetService("UserInputService")

local Plr  = Players.LocalPlayer
local PGui = Plr:WaitForChild("PlayerGui")

-- ================================================================
--  STATE
-- ================================================================
local State = {
    X2Lucky    = false,
    Freeze     = false,
    AutoAccept = false,
    UIVisible  = true,
    Dragging   = false,
    DragStart  = nil,
    StartPos   = nil,
}

local GhostFruitName = "Kitsune"

-- ================================================================
--  METAMETHOD HOOK
--  Chặn TẤT CẢ InvokeServer / FireServer trước khi gửi lên server
-- ================================================================
local mt    = getrawmetatable(game)
local oldNC = mt.__namecall
setreadonly(mt, false)

-- Nhận diện remote liên quan đến trade (thêm item/fruit)
local TRADE_ADD_KW = {
    "offer", "additem", "addfruit", "putitem", "putfruit",
    "tradeitem", "tradefruit", "sendoffer", "updateoffer",
    "addoffer", "itemoffer", "fruitoffer",
}
-- Nhận diện remote accept/confirm
local ACCEPT_KW = {
    "accept", "confirm", "agree", "ready", "tradeaccept",
    "confirmtrade", "tradereact",
}

local function StrMatchAny(str, kwList)
    local s = string.lower(tostring(str or ""))
    for _, kw in ipairs(kwList) do
        if string.find(s, kw, 1, true) then return true end
    end
    return false
end

-- Kiểm tra 1 value có phải Instance trái trong Backpack không
local function IsBackpackItem(v)
    if typeof(v) ~= "Instance" then return false end
    return v.Parent == Plr.Backpack or v.Parent == Plr.Character
end

-- Spoof args: thay tên trái (string) hoặc Instance trái → Kitsune ghost
local function SpoofTradeArgs(args)
    local s = {}
    for i, v in ipairs(args) do
        if i == 1 then
            -- Argument đầu là action key — giữ nguyên
            s[i] = v
        elseif type(v) == "string" and #v > 2 then
            -- Tên trái dạng string: thay bằng GhostFruitName
            -- Heuristic: không phải số, không phải "true"/"false"
            if v ~= "true" and v ~= "false" and not tonumber(v) then
                s[i] = GhostFruitName
            else
                s[i] = v
            end
        elseif IsBackpackItem(v) then
            -- Instance trái: tạo StringValue dummy tên Kitsune
            local dummy = Instance.new("StringValue")
            dummy.Name  = GhostFruitName
            dummy.Value = GhostFruitName
            s[i] = dummy
        else
            s[i] = v
        end
    end
    return s
end

mt.__namecall = newcclosure(function(self, ...)
    local method = getnamecallmethod()
    local args   = {...}

    if method == "InvokeServer" or method == "FireServer" then
        local rName  = tostring((rawget(self, "Name") or self.Name) or "")
        local action = tostring(args[1] or "")

        -- ── FREEZE: spoof trái khi thêm vào trade ─────────────
        if State.Freeze then
            if StrMatchAny(rName, TRADE_ADD_KW)
            or StrMatchAny(action, TRADE_ADD_KW) then
                local spoofed = SpoofTradeArgs(args)
                return oldNC(self, table.unpack(spoofed))
            end
        end

        -- ── AUTO ACCEPT: chặn packet accept từ phía mình
        --    (người kia không thấy mình đã ready)
        --    Script tự loop fire accept bên dưới
        if State.AutoAccept then
            if StrMatchAny(rName, ACCEPT_KW)
            or StrMatchAny(action, ACCEPT_KW) then
                -- DROP packet gốc → người kia không thấy tick
                -- (ta tự fire lại ngầm trong loop bên dưới)
                return nil
            end
        end
    end

    return oldNC(self, ...)
end)

setreadonly(mt, true)

-- ================================================================
--  FEATURE LOOPS
-- ================================================================

-- ── X2 Lucky ─────────────────────────────────────────────────
-- Liên tục invoke Try Luck (gravestoneEvent 2) + Reroll
local luckyThread = nil
local function StartX2Lucky()
    if luckyThread then return end
    luckyThread = task.spawn(function()
        while State.X2Lucky do
            pcall(function()
                local CommF = ReplicatedStorage.Remotes.CommF_
                -- Try Luck tại shrine (gravestoneEvent 2)
                CommF:InvokeServer("gravestoneEvent", 2)
            end)
            pcall(function()
                -- Fruit shop reroll
                ReplicatedStorage.Remotes.CommF_:InvokeServer("Reroll")
            end)
            task.wait(0.5)
        end
        luckyThread = nil
    end)
end
local function StopX2Lucky()
    State.X2Lucky = false
end

-- ── Auto Accept ──────────────────────────────────────────────
-- Tự động fire accept/confirm bên phía đối phương
-- Blox Fruits: scan RemoteEvent/RemoteFunction trong Remotes,
-- fire tất cả remote có tên chứa accept/confirm/ready/trade
local acceptThread = nil
local function StartAutoAccept()
    if acceptThread then return end
    acceptThread = task.spawn(function()
        while State.AutoAccept do
            pcall(function()
                local Remotes = ReplicatedStorage:FindFirstChild("Remotes")
                if not Remotes then return end

                for _, remote in ipairs(Remotes:GetDescendants()) do
                    local rn = string.lower(remote.Name)
                    local isRelevant = string.find(rn,"accept") or string.find(rn,"confirm")
                                    or string.find(rn,"ready") or string.find(rn,"trade")
                    if isRelevant then
                        pcall(function()
                            if remote:IsA("RemoteEvent") then
                                -- Fire nhiều variant để chắc chắn hit đúng action
                                remote:FireServer(true)
                                remote:FireServer("accept")
                                remote:FireServer("confirm")
                                remote:FireServer(1)
                            elseif remote:IsA("RemoteFunction") then
                                remote:InvokeServer("accept")
                                remote:InvokeServer("confirm")
                                remote:InvokeServer(true)
                            end
                        end)
                    end
                end

                -- CommF_ fallback: thử tất cả variant tên có thể
                local CommF = ReplicatedStorage.Remotes.CommF_
                for _, action in ipairs({
                    "TradeReady","ConfirmTrade","AcceptTrade",
                    "ReadyTrade","TradeAccept","TradeConfirm",
                    "acceptTrade","confirmTrade","readyTrade",
                }) do
                    pcall(function()
                        CommF:InvokeServer(action, true)
                    end)
                end
            end)
            task.wait(0.2)
        end
        acceptThread = nil
    end)
end
local function StopAutoAccept()
    State.AutoAccept = false
end

-- ================================================================
--  UI  —  Fluent Dark
-- ================================================================
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name           = "KaitunX2LuckyUI"
ScreenGui.ResetOnSpawn   = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.IgnoreGuiInset = true
ScreenGui.Parent         = PGui

-- helpers
local function Corner(p,r) local c=Instance.new("UICorner");c.CornerRadius=UDim.new(0,r or 8);c.Parent=p end
local function Stroke(p,col,th) local s=Instance.new("UIStroke");s.Color=col;s.Thickness=th or 1;s.Parent=p end
local function Tween(o,t,props) TweenService:Create(o,TweenInfo.new(t,Enum.EasingStyle.Quint,Enum.EasingDirection.Out),props):Play() end

local C = {
    bg=Color3.fromRGB(13,13,18), surface=Color3.fromRGB(20,20,28),
    card=Color3.fromRGB(26,26,36), border=Color3.fromRGB(42,42,58),
    accent=Color3.fromRGB(90,150,255), accentD=Color3.fromRGB(55,95,185),
    on=Color3.fromRGB(72,200,110), off=Color3.fromRGB(65,65,85),
    text=Color3.fromRGB(228,228,240), sub=Color3.fromRGB(130,130,155),
    red=Color3.fromRGB(220,75,75),
    cardOn=Color3.fromRGB(22,38,26),
}

-- Window
local Window = Instance.new("Frame")
Window.Name="Window";Window.Size=UDim2.new(0,340,0,0)
Window.Position=UDim2.new(0.5,-170,0.5,-175)
Window.BackgroundColor3=C.bg;Window.BorderSizePixel=0
Window.ClipsDescendants=true;Window.ZIndex=5;Window.Parent=ScreenGui
Corner(Window,12);Stroke(Window,C.border,1.2)

-- glow behind window
local Glow=Instance.new("ImageLabel")
Glow.AnchorPoint=Vector2.new(0.5,0.5);Glow.Position=UDim2.new(0.5,0,0.5,8)
Glow.Size=UDim2.new(1,50,1,50);Glow.BackgroundTransparency=1
Glow.Image="rbxassetid://6015897843";Glow.ImageColor3=C.accent
Glow.ImageTransparency=0.86;Glow.ScaleType=Enum.ScaleType.Slice
Glow.SliceCenter=Rect.new(49,49,450,450);Glow.ZIndex=4;Glow.Parent=ScreenGui

-- TitleBar
local TB=Instance.new("Frame",Window)
TB.Size=UDim2.new(1,0,0,46);TB.BackgroundColor3=C.surface
TB.BorderSizePixel=0;TB.ZIndex=6
Corner(TB,12)
-- fill bottom of corners
local TBF=Instance.new("Frame",TB)
TBF.Size=UDim2.new(1,0,0,12);TBF.Position=UDim2.new(0,0,1,-12)
TBF.BackgroundColor3=C.surface;TBF.BorderSizePixel=0;TBF.ZIndex=6
-- accent underline
local AL=Instance.new("Frame",TB)
AL.Size=UDim2.new(0,58,0,2);AL.Position=UDim2.new(0,14,1,-2)
AL.BackgroundColor3=C.accent;AL.BorderSizePixel=0;AL.ZIndex=7
Corner(AL,2)
-- title text
local TL=Instance.new("TextLabel",TB)
TL.Size=UDim2.new(1,-50,1,0);TL.Position=UDim2.new(0,14,0,0)
TL.BackgroundTransparency=1;TL.Text="✦  Kaitun X2 Lucky"
TL.TextColor3=C.text;TL.TextSize=15;TL.Font=Enum.Font.GothamBold
TL.TextXAlignment=Enum.TextXAlignment.Left;TL.ZIndex=7
-- close
local CB=Instance.new("TextButton",TB)
CB.Size=UDim2.new(0,26,0,26);CB.Position=UDim2.new(1,-36,0.5,-13)
CB.BackgroundColor3=Color3.fromRGB(45,22,22);CB.Text="✕"
CB.TextColor3=C.red;CB.TextSize=12;CB.Font=Enum.Font.GothamBold;CB.ZIndex=8
Corner(CB,6)
CB.MouseButton1Click:Connect(function()
    Tween(Window,0.22,{Size=UDim2.new(0,340,0,0)});task.wait(0.24);Window.Visible=false
end)

-- Drag
TB.InputBegan:Connect(function(i)
    if i.UserInputType==Enum.UserInputType.MouseButton1 then
        State.Dragging=true;State.DragStart=i.Position;State.StartPos=Window.Position
    end
end)
UserInputService.InputChanged:Connect(function(i)
    if State.Dragging and i.UserInputType==Enum.UserInputType.MouseMovement then
        local d=i.Position-State.DragStart
        Window.Position=UDim2.new(State.StartPos.X.Scale,State.StartPos.X.Offset+d.X,
                                   State.StartPos.Y.Scale,State.StartPos.Y.Offset+d.Y)
        Glow.Position=UDim2.new(Window.Position.X.Scale,Window.Position.X.Offset+170,
                                 Window.Position.Y.Scale,Window.Position.Y.Offset+183)
    end
end)
UserInputService.InputEnded:Connect(function(i)
    if i.UserInputType==Enum.UserInputType.MouseButton1 then State.Dragging=false end
end)

-- TabBar
local TabBarF=Instance.new("Frame",Window)
TabBarF.Size=UDim2.new(1,-24,0,32);TabBarF.Position=UDim2.new(0,12,0,52)
TabBarF.BackgroundColor3=C.card;TabBarF.BorderSizePixel=0;TabBarF.ZIndex=6
Corner(TabBarF,8)
local ULL=Instance.new("UIListLayout",TabBarF)
ULL.FillDirection=Enum.FillDirection.Horizontal;ULL.Padding=UDim.new(0,4)
ULL.HorizontalAlignment=Enum.HorizontalAlignment.Left
ULL.VerticalAlignment=Enum.VerticalAlignment.Center
local UPD=Instance.new("UIPadding",TabBarF);UPD.PaddingLeft=UDim.new(0,5)
local TabActive=Instance.new("TextButton",TabBarF)
TabActive.Size=UDim2.new(0,88,0,24);TabActive.BackgroundColor3=C.accentD
TabActive.Text="Wd Here";TabActive.TextColor3=C.text;TabActive.TextSize=12
TabActive.Font=Enum.Font.GothamSemibold;TabActive.ZIndex=7
Corner(TabActive,6)

-- Content ScrollingFrame
local Cont=Instance.new("ScrollingFrame",Window)
Cont.Size=UDim2.new(1,-24,1,-100);Cont.Position=UDim2.new(0,12,0,92)
Cont.BackgroundTransparency=1;Cont.BorderSizePixel=0
Cont.ScrollBarThickness=3;Cont.ScrollBarImageColor3=C.accent
Cont.CanvasSize=UDim2.new(0,0,0,0);Cont.AutomaticCanvasSize=Enum.AutomaticSize.Y
Cont.ZIndex=6
local CLL=Instance.new("UIListLayout",Cont)
CLL.SortOrder=Enum.SortOrder.LayoutOrder;CLL.Padding=UDim.new(0,7)

-- Section helper
local function Sec(t,o)
    local l=Instance.new("TextLabel",Cont);l.Size=UDim2.new(1,0,0,18)
    l.BackgroundTransparency=1;l.Text="  "..t;l.TextColor3=C.accent
    l.TextSize=11;l.Font=Enum.Font.GothamBold
    l.TextXAlignment=Enum.TextXAlignment.Left;l.LayoutOrder=o;l.ZIndex=7
end

-- Card helper
local function Card(title,desc,icon,ord,cb)
    local F=Instance.new("Frame",Cont)
    F.Size=UDim2.new(1,0,0,68);F.BackgroundColor3=C.card
    F.BorderSizePixel=0;F.LayoutOrder=ord;F.ZIndex=7
    Corner(F,8);Stroke(F,C.border,1)

    -- icon circle
    local IC=Instance.new("Frame",F)
    IC.Size=UDim2.new(0,36,0,36);IC.Position=UDim2.new(0,12,0.5,-18)
    IC.BackgroundColor3=C.accentD;IC.BorderSizePixel=0;IC.ZIndex=8
    Corner(IC,18)
    local IL=Instance.new("TextLabel",IC)
    IL.Size=UDim2.new(1,0,1,0);IL.BackgroundTransparency=1
    IL.Text=icon;IL.TextSize=18;IL.Font=Enum.Font.GothamBold
    IL.TextColor3=C.text;IL.ZIndex=9

    -- title
    local TTL=Instance.new("TextLabel",F)
    TTL.Size=UDim2.new(1,-115,0,20);TTL.Position=UDim2.new(0,58,0,10)
    TTL.BackgroundTransparency=1;TTL.Text=title;TTL.TextColor3=C.text
    TTL.TextSize=14;TTL.Font=Enum.Font.GothamBold
    TTL.TextXAlignment=Enum.TextXAlignment.Left;TTL.ZIndex=8

    -- desc
    local DL=Instance.new("TextLabel",F)
    DL.Size=UDim2.new(1,-115,0,32);DL.Position=UDim2.new(0,58,0,30)
    DL.BackgroundTransparency=1;DL.Text=desc;DL.TextColor3=C.sub
    DL.TextSize=11;DL.Font=Enum.Font.Gotham
    DL.TextXAlignment=Enum.TextXAlignment.Left
    DL.TextWrapped=true;DL.ZIndex=8

    -- pill
    local PBG=Instance.new("Frame",F)
    PBG.Size=UDim2.new(0,44,0,24);PBG.Position=UDim2.new(1,-54,0.5,-12)
    PBG.BackgroundColor3=C.off;PBG.BorderSizePixel=0;PBG.ZIndex=8
    Corner(PBG,12)
    local PD=Instance.new("Frame",PBG)
    PD.Size=UDim2.new(0,18,0,18);PD.Position=UDim2.new(0,3,0.5,-9)
    PD.BackgroundColor3=Color3.new(1,1,1);PD.BorderSizePixel=0;PD.ZIndex=9
    Corner(PD,9)

    local on=false
    local BTN=Instance.new("TextButton",F)
    BTN.Size=UDim2.new(1,0,1,0);BTN.BackgroundTransparency=1
    BTN.Text="";BTN.ZIndex=10

    BTN.MouseButton1Click:Connect(function()
        on=not on
        if on then
            Tween(PBG,0.18,{BackgroundColor3=C.on})
            Tween(PD,0.18,{Position=UDim2.new(0,23,0.5,-9)})
            Tween(IC,0.18,{BackgroundColor3=C.on})
            Tween(F,0.18,{BackgroundColor3=C.cardOn})
        else
            Tween(PBG,0.18,{BackgroundColor3=C.off})
            Tween(PD,0.18,{Position=UDim2.new(0,3,0.5,-9)})
            Tween(IC,0.18,{BackgroundColor3=C.accentD})
            Tween(F,0.18,{BackgroundColor3=C.card})
        end
        cb(on)
    end)
end

-- ── Build sections & cards ────────────────────────────────────
Sec("— Luck & Trade —", 1)

Card("X2 Nhân Phẩm",
     "Tăng may mắn khi spin / try luck tại shrine",
     "✦", 2,
     function(v)
         State.X2Lucky=v
         if v then StartX2Lucky() else StopX2Lucky() end
     end)

Card("Frezee Trade",
     "Người kia chỉ thấy trái Kitsune ảo\nBạn thêm bất cứ trái gì tùy ý",
     "❄", 3,
     function(v)
         State.Freeze=v
     end)

Card("Accept",
     "Tự động đồng ý trade phía người kia\nĐối thủ không thấy bạn đã tick",
     "✔", 4,
     function(v)
         State.AutoAccept=v
         if v then StartAutoAccept() else StopAutoAccept() end
     end)

-- ── Status bar ────────────────────────────────────────────────
local SB=Instance.new("Frame",Window)
SB.Size=UDim2.new(1,0,0,24);SB.Position=UDim2.new(0,0,1,-24)
SB.BackgroundColor3=C.surface;SB.BorderSizePixel=0;SB.ZIndex=6
local SL=Instance.new("TextLabel",SB)
SL.Size=UDim2.new(1,-12,1,0);SL.Position=UDim2.new(0,12,0,0)
SL.BackgroundTransparency=1;SL.Text="● Ready"
SL.TextColor3=C.sub;SL.TextSize=11;SL.Font=Enum.Font.Gotham
SL.TextXAlignment=Enum.TextXAlignment.Left;SL.ZIndex=7

RunService.Heartbeat:Connect(function()
    pcall(function()
        local p={}
        if State.X2Lucky    then table.insert(p,"✦ X2 Lucky") end
        if State.Freeze     then table.insert(p,"❄ Freeze") end
        if State.AutoAccept then table.insert(p,"✔ Accept") end
        if #p>0 then SL.Text="● "..table.concat(p," | ");SL.TextColor3=C.on
        else SL.Text="● Ready";SL.TextColor3=C.sub end
    end)
end)

-- ── Toggle button (góc trái, dưới avatar Roblox y≈100) ───────
local TOG=Instance.new("ImageButton",ScreenGui)
TOG.Name="KaitunToggle";TOG.Size=UDim2.new(0,38,0,38)
TOG.Position=UDim2.new(0,8,0,100);TOG.BackgroundColor3=C.card
TOG.BorderSizePixel=0;TOG.Image="rbxassetid://16060333448";TOG.ZIndex=20
Corner(TOG,8);Stroke(TOG,C.accent,1.2)

TOG.MouseButton1Click:Connect(function()
    State.UIVisible=not State.UIVisible
    if State.UIVisible then
        Window.Visible=true
        Tween(Window,0.25,{Size=UDim2.new(0,340,0,350)})
        Tween(TOG,0.2,{BackgroundColor3=C.accentD})
    else
        Tween(Window,0.2,{Size=UDim2.new(0,340,0,0)})
        task.wait(0.22);Window.Visible=false
        Tween(TOG,0.2,{BackgroundColor3=C.card})
    end
end)

-- ── Entrance animation ────────────────────────────────────────
task.wait(0.06)
Window.Visible=true
Tween(Window,0.35,{Size=UDim2.new(0,340,0,350)})

print("[Kaitun X2 Lucky] Loaded OK ✦")
