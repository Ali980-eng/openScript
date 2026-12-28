<#
.DESCRIPTION
    Reusable helpers for creating and composing Windows Forms interfaces in PowerShell.
    Importing this module does not load Windows Forms; the assemblies are loaded when
    a GUI function is first called.

.NOTES
    Requirements:
    - Windows with Windows Forms available.
    - An STA PowerShell thread. Start PowerShell with -Sta if needed.

    Import with:
        Import-Module ./gui.psm1

    The aliases getMainForm, newLabel, and newButton are retained for compatibility.
#>

$script:GuiInitialized = $false

function Initialize-Gui {
    <#
    .SYNOPSIS
        Loads the Windows Forms assemblies for this module.

    .DESCRIPTION
        Loads System.Windows.Forms and System.Drawing. The assemblies are loaded only
        once per module session. Other GUI functions call this function automatically.

    .EXAMPLE
        Initialize-Gui

        Loads the assemblies before creating GUI controls.

    .NOTES
        Requires Windows and an STA PowerShell thread. Throws if either requirement
        is not met.
    #>
    [CmdletBinding()]
    param()

    if ($env:OS -ne 'Windows_NT') {
        throw 'The GUI module requires Windows and Windows Forms.'
    }

    if ([System.Threading.Thread]::CurrentThread.ApartmentState -ne 'STA') {
        throw 'Windows Forms requires an STA PowerShell thread. Start PowerShell with -Sta.'
    }

    if (-not $script:GuiInitialized) {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
        Add-Type -AssemblyName System.Drawing -ErrorAction Stop
        $script:GuiInitialized = $true
    }
}

function Set-GuiProperties {
    <#
    .SYNOPSIS
        Sets writable properties on an existing Windows Forms control.

    .DESCRIPTION
        Applies each name/value pair in the Properties hashtable to the specified
        control. Property names are matched without regard to case. Returns the same
        control so it can be assigned or piped to another command.

    .PARAMETER Control
        The Windows Forms control whose properties will be changed.

    .PARAMETER Properties
        A hashtable of writable property names and values.

    .OUTPUTS
        System.Windows.Forms.Control

    .EXAMPLE
        Set-GuiProperties -Control $label -Properties @{
            Text      = 'Ready'
            ForeColor = [System.Drawing.Color]::DarkGreen
        } | Out-Null

        Changes the label text and foreground color.

    .NOTES
        Throws if Control is not a Windows Forms control or a property is missing
        or read-only.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object]$Control,

        [Parameter(Mandatory)]
        [hashtable]$Properties
    )

    Initialize-Gui

    if ($Control -isnot [System.Windows.Forms.Control]) {
        throw 'Control must be a Windows Forms control created by this module or Windows Forms.'
    }

    foreach ($propertyName in $Properties.Keys) {
        $property = $Control.GetType().GetProperty(
            [string]$propertyName,
            [System.Reflection.BindingFlags]'Instance, Public, IgnoreCase'
        )

        if ($null -eq $property -or -not $property.CanWrite) {
            throw "Control type '$($Control.GetType().Name)' does not have a writable property named '$propertyName'."
        }

        $Control.$propertyName = $Properties[$propertyName]
    }

    return $Control
}

function New-GuiControl {
    <#
    .SYNOPSIS
        Creates a Windows Forms control by type name.

    .DESCRIPTION
        Creates a control from the System.Windows.Forms namespace and applies the
        optional Properties hashtable. Use this factory for control types that do
        not have a dedicated New-Gui* function.

    .PARAMETER TypeName
        The Windows Forms control type name without the System.Windows.Forms prefix,
        such as TextBox, CheckBox, or ListBox.

    .PARAMETER Properties
        A hashtable of writable properties to set on the new control.

    .OUTPUTS
        System.Windows.Forms.Control

    .EXAMPLE
        $textBox = New-GuiControl -TypeName TextBox -Properties @{
            Text     = 'Enter a value'
            Location = [System.Drawing.Point]::new(20, 60)
            Width    = 180
        }

        Creates a text box and sets its initial text, position, and width.

    .NOTES
        Throws if TypeName is not a Windows Forms control or a requested property
        is not writable.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$TypeName,

        [hashtable]$Properties = @{}
    )

    Initialize-Gui

    $controlType = [System.Windows.Forms.Control].Assembly.GetType(
        "System.Windows.Forms.$TypeName",
        $false,
        $true
    )

    if ($null -eq $controlType -or -not $controlType.IsSubclassOf([System.Windows.Forms.Control])) {
        throw "'$TypeName' is not a Windows Forms control type."
    }

    $control = [System.Activator]::CreateInstance($controlType)
    if ($Properties.Count -gt 0) {
        $control = Set-GuiProperties -Control $control -Properties $Properties
    }

    return $control
}

function New-GuiForm {
    <#
    .SYNOPSIS
        Creates a Windows Forms window.

    .DESCRIPTION
        Creates a form with a title, client size, background color, and centered
        start position. Use Properties to add or override form properties.

    .PARAMETER Title
        The window title. Defaults to Windows Forms Application.

    .PARAMETER Width
        The client area width in pixels. Defaults to 500; valid values are 1–32767.

    .PARAMETER Height
        The client area height in pixels. Defaults to 300; valid values are 1–32767.

    .PARAMETER BackColor
        A named background color. Defaults to White.

    .PARAMETER Properties
        A hashtable of additional or overriding writable form properties.

    .OUTPUTS
        System.Windows.Forms.Form

    .EXAMPLE
        $form = New-GuiForm -Title 'Hello world' -Width 500 -Height 300 -BackColor White

        Creates a centered white form with the specified title and size.

    .EXAMPLE
        $form = New-GuiForm -Properties @{
            Text          = 'Settings'
            ClientSize    = [System.Drawing.Size]::new(640, 400)
            StartPosition = 'CenterScreen'
            BackColor     = [System.Drawing.Color]::LightGray
        }

        Creates a form and overrides its default properties.
    #>
    [CmdletBinding()]
    param(
        [string]$Title = 'Windows Forms Application',
        [ValidateRange(1, 32767)]
        [int]$Width = 500,
        [ValidateRange(1, 32767)]
        [int]$Height = 300,
        [string]$BackColor = 'White',
        [hashtable]$Properties = @{}
    )

    $formProperties = @{
        Text        = $Title
        ClientSize  = [System.Drawing.Size]::new($Width, $Height)
        BackColor   = [System.Drawing.Color]::FromName($BackColor)
        StartPosition = 'CenterScreen'
    }

    foreach ($propertyName in $Properties.Keys) {
        $formProperties[$propertyName] = $Properties[$propertyName]
    }

    return New-GuiControl -TypeName Form -Properties $formProperties
}

function New-GuiLabel {
    <#
    .SYNOPSIS
        Creates a Windows Forms label.

    .DESCRIPTION
        Creates a label with the specified text, location, and auto-size setting.
        Use Properties to set additional or overriding label properties.

    .PARAMETER Text
        The text displayed by the label. Defaults to an empty string.

    .PARAMETER Location
        The label position in its parent control. Defaults to point (20, 20).

    .PARAMETER AutoSize
        Whether the label automatically sizes to fit its text. Defaults to true.

    .PARAMETER Properties
        A hashtable of additional or overriding writable label properties.

    .OUTPUTS
        System.Windows.Forms.Label

    .EXAMPLE
        $label = New-GuiLabel -Text 'Welcome' `
            -Location ([System.Drawing.Point]::new(20, 30)) `
            -Properties @{
                Font      = [System.Drawing.Font]::new('Verdana', 18, [System.Drawing.FontStyle]::Bold)
                ForeColor = [System.Drawing.Color]::DarkBlue
            }

        Creates a bold, dark blue label at the specified position.
    #>
    [CmdletBinding()]
    param(
        [string]$Text = '',
        [System.Drawing.Point]$Location = [System.Drawing.Point]::new(20, 20),
        [bool]$AutoSize = $true,
        [hashtable]$Properties = @{}
    )

    $labelProperties = @{
        Text     = $Text
        Location = $Location
        AutoSize = $AutoSize
    }

    foreach ($propertyName in $Properties.Keys) {
        $labelProperties[$propertyName] = $Properties[$propertyName]
    }

    return New-GuiControl -TypeName Label -Properties $labelProperties
}

function New-GuiButton {
    <#
    .SYNOPSIS
        Creates a Windows Forms button and optionally registers a click handler.

    .DESCRIPTION
        Creates a button with the specified text, location, and auto-size setting.
        Use OnClick to provide a script block that runs when the button is clicked.
        Use Properties to set additional or overriding button properties.

    .PARAMETER Text
        The text displayed on the button. Defaults to Button.

    .PARAMETER Location
        The button position in its parent control. Defaults to point (20, 20).

    .PARAMETER AutoSize
        Whether the button automatically sizes to fit its text. Defaults to true.

    .PARAMETER OnClick
        An optional script block to run when the button is clicked.

    .PARAMETER Properties
        A hashtable of additional or overriding writable button properties.

    .OUTPUTS
        System.Windows.Forms.Button

    .EXAMPLE
        $button = New-GuiButton -Text 'Say hello' `
            -Location ([System.Drawing.Point]::new(20, 80)) `
            -OnClick {
                $label.Text = 'Hello!'
            }

        Creates a button that changes the existing label text when clicked.

    .NOTES
        The example's $label variable must refer to a label in the calling script.
    #>
    [CmdletBinding()]
    param(
        [string]$Text = 'Button',
        [System.Drawing.Point]$Location = [System.Drawing.Point]::new(20, 20),
        [bool]$AutoSize = $true,
        [scriptblock]$OnClick,
        [hashtable]$Properties = @{}
    )

    $buttonProperties = @{
        Text     = $Text
        Location = $Location
        AutoSize = $AutoSize
    }

    foreach ($propertyName in $Properties.Keys) {
        $buttonProperties[$propertyName] = $Properties[$propertyName]
    }

    $button = New-GuiControl -TypeName Button -Properties $buttonProperties
    if ($null -ne $OnClick) {
        $button.Add_Click($OnClick)
    }

    return $button
}

function Add-GuiControl {
    <#
    .SYNOPSIS
        Adds a Windows Forms control to a parent control.

    .DESCRIPTION
        Adds the specified child control to the parent's Controls collection.
        Returns the child control that was added.

    .PARAMETER Parent
        The parent Windows Forms control, such as a form or panel.

    .PARAMETER Control
        The Windows Forms control to add to the parent.

    .OUTPUTS
        System.Windows.Forms.Control

    .EXAMPLE
        Add-GuiControl -Parent $form -Control $label | Out-Null

        Adds the label to the form and suppresses the returned label object.

    .NOTES
        Throws if either argument is not a Windows Forms control.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object]$Parent,

        [Parameter(Mandatory)]
        [object]$Control
    )

    Initialize-Gui

    if ($Parent -isnot [System.Windows.Forms.Control]) {
        throw 'Parent must be a Windows Forms control.'
    }
    if ($Control -isnot [System.Windows.Forms.Control]) {
        throw 'Control must be a Windows Forms control.'
    }

    $Parent.Controls.Add($Control)
    return $Control
}

function Show-GuiForm {
    <#
    .SYNOPSIS
        Displays a Windows Forms window.

    .DESCRIPTION
        Displays a modal dialog by default. Specify Modeless to display the form
        without blocking the calling script.

    .PARAMETER Form
        The Windows Forms form to display.

    .PARAMETER Modeless
        Displays the form non-modally when specified.

    .OUTPUTS
        System.Windows.Forms.DialogResult for a modal form; System.Windows.Forms.Form
        for a modeless form.

    .EXAMPLE
        $form = New-GuiForm -Title 'Dialog'
        $result = Show-GuiForm -Form $form
        $form.Dispose()

        Displays a modal form, saves its dialog result, and disposes the form.

    .EXAMPLE
        $form = New-GuiForm -Title 'Non-modal window'
        $shownForm = Show-GuiForm -Form $form -Modeless

        Displays a non-modal form. Dispose of $shownForm when it is no longer needed.

    .NOTES
        Throws if Form is not a Windows Forms Form.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object]$Form,

        [switch]$Modeless
    )

    Initialize-Gui

    if ($Form -isnot [System.Windows.Forms.Form]) {
        throw 'Form must be a Windows Forms Form.'
    }

    if ($Modeless) {
        $Form.Show()
        return $Form
    }

    return $Form.ShowDialog()
}

# Compatibility aliases for the original function names.
Set-Alias -Name getMainForm -Value New-GuiForm
Set-Alias -Name newLabel -Value New-GuiLabel
Set-Alias -Name newButton -Value New-GuiButton

Export-ModuleMember -Function Initialize-Gui, Set-GuiProperties, New-GuiControl, New-GuiForm, New-GuiLabel, New-GuiButton, Add-GuiControl, Show-GuiForm -Alias getMainForm, newLabel, newButton
