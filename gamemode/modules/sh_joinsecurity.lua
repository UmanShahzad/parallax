local MODULE = MODULE

MODULE.name = "Join Security"
MODULE.author = "bloodycop6385"

ax.config:Add("joinsecurity.antifamilyshare", ax.type.bool, true, {
    description = "joinsecurity.antifamilyshare.help",
    subCategory = "joinsecurity",
    category = "general",
})

ax.config:Add("joinsecurity.versionmismatch", ax.type.bool, false, {
    description = "joinsecurity.versionmismatch.help",
    subCategory = "joinsecurity",
    category = "general",
})

ax.config:Add("joinsecurity.versionmismatch.branchmatch", ax.type.bool, false, {
    description = "joinsecurity.versionmismatch.branchmatch.help",
    subCategory = "joinsecurity",
    category = "general",
})

ax.config:Add("joinsecurity.antivpn", ax.type.bool, false, {
    description = "joinsecurity.antivpn.help",
    subCategory = "joinsecurity",
    category = "general",
})

ax.config:Add("joinsecurity.antivpn.provider", ax.type.array, "proxycheck", {
    description = "joinsecurity.antivpn.provider.help",
    subCategory = "joinsecurity",
    category = "general",
    choices = {
        ["proxycheck"] = "proxycheck.io",
        ["vpndetection"] = "VPNDetection"
    }
})

ax.config:Add("joinsecurity.antivpn.key", ax.type.string, "", {
    description = "joinsecurity.antivpn.key.help",
    subCategory = "joinsecurity",
    category = "general",
    bServerOnly = true,
})

ax.localization:Register("en", {
    ["subcategory.joinsecurity"] = "Join Security",

    ["config.joinsecurity.antifamilyshare"] = "Anti-Family Share",
    ["config.joinsecurity.antifamilyshare.help"] = "Kicks players that have the game via family sharing.",

    ["joinsecurity.antifamilyshare.kick_msg"] = "You must own the game, not play it via family sharing.",

    ["config.joinsecurity.versionmismatch"] = "Version Mismatch",
    ["config.joinsecurity.versionmismatch.help"] = "Kicks players with mismatched client versions.",

    ["config.joinsecurity.antivpn"] = "Anti-VPN",
    ["config.joinsecurity.antivpn.help"] = "Kicks players using VPN services.",
    ["config.joinsecurity.antivpn.provider"] = "Anti-VPN Provider",
    ["config.joinsecurity.antivpn.provider.help"] = "The service that checks each joining player's IP address.",
    ["config.joinsecurity.antivpn.key"] = "Anti-VPN API Key",
    ["config.joinsecurity.antivpn.key.help"] = "Optional API key for the selected provider. VPNDetection answers without one, but its VPN flag needs a free key.",

    ["config.joinsecurity.versionmismatch.branchmatch"] = "Branch Match",
    ["config.joinsecurity.versionmismatch.branchmatch.help"] = "Only kicks players with mismatched client versions on the same branch as the server.",

    ["joinsecurity.versionmismatch.kick_msg"] = "Your client version does not match the server's version.\nYours: %s\nServer: %s",
})

if ( SERVER ) then
    concommand.Add("ax_joinsecurity_toggle_familyshare", function(client, cmd, args)
        local value = ax.config:Get("joinsecurity.antifamilyshare", true)
        ax.config:Set("joinsecurity.antifamilyshare", !value)

        print("Anti-Family Share toggled to: " .. tostring(!value))
    end)

    concommand.Add("ax_joinsecurity_toggle_versionmismatch", function(client, cmd, args)
        local value = ax.config:Get("joinsecurity.versionmismatch", true)
        ax.config:Set("joinsecurity.versionmismatch", !value)
        print("Version Mismatch toggled to: " .. tostring(!value))
    end)

    concommand.Add("ax_joinsecurity_toggle_versionmismatch_branchmatch", function(client, cmd, args)
        local value = ax.config:Get("joinsecurity.versionmismatch.branchmatch", true)
        ax.config:Set("joinsecurity.versionmismatch.branchmatch", !value)
        print("Version Mismatch Branch Match toggled to: " .. tostring(!value))
    end)

    MODULE.GMODVERSION  = VERSION
    MODULE.GMODBRANCH   = BRANCH
    MODULE.ProxyURL = "https://proxycheck.io/v3/"
    MODULE.VPNDetectionURL = "https://api.vpndetection.io/"

    -- Each provider builds its request and reads its answer: true is a VPN, false is not, nil is unknown.
    MODULE.AntiVPNProviders = {
        proxycheck = {
            Request = function(ip, key)
                local url = MODULE.ProxyURL .. ip
                if ( key != "" ) then
                    url = url .. "?key=" .. key
                end

                return url, {}
            end,
            IsVPN = function(data, ip)
                local result = data[ip]
                if ( !istable(result) or !istable(result.detections) ) then return nil end

                return result.detections.vpn == true
            end,
        },
        vpndetection = {
            Request = function(ip, key)
                local headers = {}
                if ( key != "" ) then
                    headers["Authorization"] = "Bearer " .. key
                end

                return MODULE.VPNDetectionURL .. ip, headers
            end,
            IsVPN = function(data, ip)
                if ( data.is_vpn == nil ) then
                    if ( !MODULE.bWarnedVPNDetectionKey ) then
                        MODULE.bWarnedVPNDetectionKey = true
                        print("VPNDetection answered without its VPN flag; set joinsecurity.antivpn.key to a free key from https://vpndetection.io")
                    end

                    return nil
                end

                return data.is_vpn == true
            end,
        },
    }

    function MODULE:PlayerAuthed(client, steamid, _)
        if ( game.SinglePlayer() ) then return end

        if ( ax.config:Get("joinsecurity.antivpn", true) ) then
            local ip = string.match(client:IPAddress(), "^[^:]+")
            local provider = self.AntiVPNProviders[ax.config:Get("joinsecurity.antivpn.provider", "proxycheck")] or self.AntiVPNProviders.proxycheck
            local url, headers = provider.Request(ip, ax.config:Get("joinsecurity.antivpn.key", ""))

            http.Fetch(url, function(body, size, responseHeaders, responseCode)
                if ( responseCode != 200 ) then return end
                if ( !IsValid(client) ) then return end

                local data = util.JSONToTable(body)
                if ( !istable(data) ) then return end

                if ( provider.IsVPN(data, ip) == true ) then
                    client:Kick(ax.localization:GetPhrase("joinsecurity.antivpn.kick_msg") or "You are not allowed to use a VPN.")
                    print("Player " .. client:SteamName() .. "(" .. client:SteamID64() .. ")" .. " has been kicked for using a VPN.")
                end
            end, function(error)
                print("Error fetching proxy check data for player " .. client:SteamName() .. ": " .. error)
            end, headers)
        end

        if ( ax.config:Get("joinsecurity.antifamilyshare", true) ) then
            local sid64Owner = client:OwnerSteamID64()
            local sid64 = util.SteamIDTo64(steamid)

            if ( sid64Owner != sid64 ) then
                client:Kick(ax.localization:GetPhrase("joinsecurity.antifamilyshare.kick_msg") or "You must own the game, not play it via family sharing.")
                print("Player " .. client:SteamName() .. "(" .. client:SteamID64() .. ")" .. " has been kicked for anti-family share violation.")
                return
            end
        end
    end

    ax.net:Hook("joinsecurity.versioncheck", function(client, clientVersion, clientBranch)
        if ( game.SinglePlayer() ) then return end
        if ( !ax.config:Get("joinsecurity.versionmismatch", true) ) then return end

        if ( ( ax.config:Get("config.joinsecurity.versionmismatch.branchmatch", true) and clientBranch == MODULE.GMODBRANCH ) and clientVersion != MODULE.GMODVERSION ) then
            client:Kick(string.format(ax.localization:GetPhrase("joinsecurity.versionmismatch.kick_msg", clientVersion, MODULE.GMODVERSION) or "Your client version does not match the server's version.\nYours: %s\nServer: %s", clientVersion, MODULE.GMODVERSION))
            print("Player " .. client:SteamName() .. "(" .. client:SteamID64() .. ")" .. " has been kicked for version mismatch.")
            return
        end
    end)
else
    function MODULE:OnClientCached()
        if ( game.SinglePlayer() ) then return end

        ax.net:Start("joinsecurity.versioncheck", VERSION, BRANCH)
    end
end
