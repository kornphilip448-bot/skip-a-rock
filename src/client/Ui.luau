--!strict
-- Small helpers for building chunky, simulator-style UI in code.

local TweenService = game:GetService("TweenService")

local Ui = {}

Ui.Font = Enum.Font.FredokaOne
Ui.Colors = {
	Panel = Color3.fromRGB(30, 38, 66),
	PanelLight = Color3.fromRGB(48, 60, 100),
	Green = Color3.fromRGB(80, 210, 90),
	Blue = Color3.fromRGB(60, 150, 255),
	Yellow = Color3.fromRGB(255, 200, 50),
	Red = Color3.fromRGB(240, 70, 70),
	Purple = Color3.fromRGB(170, 90, 255),
	Pink = Color3.fromRGB(255, 90, 170),
	White = Color3.new(1, 1, 1),
}

function Ui.new(className: string, props: { [string]: any }, children: { Instance }?): any
	local inst = Instance.new(className)
	for k, v in props do
		if k ~= "Parent" then
			(inst :: any)[k] = v
		end
	end
	if children then
		for _, child in children do
			child.Parent = inst
		end
	end
	if props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end

function Ui.corner(radius: number?): UICorner
	return Ui.new("UICorner", { CornerRadius = UDim.new(0, radius or 12) })
end

function Ui.stroke(thickness: number?, color: Color3?): UIStroke
	return Ui.new("UIStroke", {
		Thickness = thickness or 3,
		Color = color or Color3.new(0, 0, 0),
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

function Ui.textStroke(thickness: number?): UIStroke
	return Ui.new("UIStroke", { Thickness = thickness or 2, Color = Color3.new(0, 0, 0) })
end

function Ui.gradient(top: Color3, bottom: Color3): UIGradient
	return Ui.new("UIGradient", {
		Color = ColorSequence.new(top, bottom),
		Rotation = 90,
	})
end

function Ui.label(props: { [string]: any }): TextLabel
	local defaults = {
		BackgroundTransparency = 1,
		Font = Ui.Font,
		TextColor3 = Ui.Colors.White,
		TextScaled = true,
	}
	for k, v in props do
		defaults[k] = v
	end
	return Ui.new("TextLabel", defaults, { Ui.textStroke(2) })
end

-- A chunky 3D-ish button: colored face, darker bottom edge, bounce on press.
function Ui.button(props: { [string]: any }, onClick: () -> ()): TextButton
	local color: Color3 = props.Color or Ui.Colors.Green
	local button = Ui.new("TextButton", {
		Name = props.Name or "Button",
		Size = props.Size or UDim2.fromOffset(160, 56),
		Position = props.Position or UDim2.new(),
		AnchorPoint = props.AnchorPoint or Vector2.new(),
		BackgroundColor3 = color,
		AutoButtonColor = false,
		Text = "",
		LayoutOrder = props.LayoutOrder or 0,
		Parent = props.Parent,
	}, {
		Ui.corner(14),
		Ui.stroke(3),
		Ui.gradient(color:Lerp(Color3.new(1, 1, 1), 0.25), color:Lerp(Color3.new(0, 0, 0), 0.2)),
	})
	Ui.label({
		Name = "Text",
		Size = UDim2.new(1, -12, 1, -10),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Text = props.Text or "",
		Parent = button,
	})
	local scale = Ui.new("UIScale", { Parent = button })
	button.MouseEnter:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.1), { Scale = 1.06 }):Play()
	end)
	button.MouseLeave:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.1), { Scale = 1 }):Play()
	end)
	button.Activated:Connect(function()
		scale.Scale = 0.9
		TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		onClick()
	end)
	return button
end

function Ui.setText(button: Instance, text: string)
	local label = button:FindFirstChild("Text") :: TextLabel?
	if label then
		label.Text = text
	end
end

-- A centered window with a title and a close button. Returns (window, content frame).
function Ui.window(parent: Instance, title: string, color: Color3): (Frame, ScrollingFrame)
	local window = Ui.new("Frame", {
		Name = title,
		Size = UDim2.fromScale(0.55, 0.7),
		Position = UDim2.fromScale(0.5, 0.52),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Ui.Colors.Panel,
		Visible = false,
		Parent = parent,
	}, {
		Ui.corner(18),
		Ui.stroke(4),
		Ui.new("UISizeConstraint", { MaxSize = Vector2.new(720, 560), MinSize = Vector2.new(300, 280) }),
	})
	local header = Ui.new("Frame", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, 56),
		BackgroundColor3 = color,
		Parent = window,
	}, { Ui.corner(18), Ui.gradient(color:Lerp(Color3.new(1, 1, 1), 0.2), color) })
	Ui.label({
		Size = UDim2.new(1, -80, 1, -12),
		Position = UDim2.fromOffset(16, 6),
		Text = title,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = header,
	})
	Ui.button({
		Name = "Close",
		Size = UDim2.fromOffset(44, 44),
		Position = UDim2.new(1, -8, 0, 6),
		AnchorPoint = Vector2.new(1, 0),
		Color = Ui.Colors.Red,
		Text = "X",
		Parent = header,
	}, function()
		window.Visible = false
	end)
	local content = Ui.new("ScrollingFrame", {
		Name = "Content",
		Size = UDim2.new(1, -24, 1, -72),
		Position = UDim2.fromOffset(12, 64),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 8,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Parent = window,
	}, {
		Ui.new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	return window, content
end

-- Pop an element in with a bounce.
function Ui.pop(gui: GuiObject)
	local scale = gui:FindFirstChildOfClass("UIScale") or Ui.new("UIScale", { Parent = gui })
	scale.Scale = 0.4
	TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 }):Play()
end

return Ui
