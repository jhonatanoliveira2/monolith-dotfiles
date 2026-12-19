hl.on("hyprland.start", function()
    local startupCommands = {
        "hypridle",
        "awww-daemon",
        "bash " .. os.getenv("HOME") .. "/.config/quickshell/scripts/start.sh",   -- quickshell without THP (less RAM)
        -- no polkit agent here: the shell is the agent (quickshell/polkit/, its own authentication dialog)
        "wallpaper-menu --restore",
        -- clipboard history (cliphist; text and images) for the shell's clipboard overlay, Super+V
        "bash " .. os.getenv("HOME") .. "/.config/hypr/scripts/clipboard.sh watch",
    }

    -- exec_cmd already detaches the process
    for _, command in ipairs(startupCommands) do
        hl.exec_cmd(command)
    end
end)
