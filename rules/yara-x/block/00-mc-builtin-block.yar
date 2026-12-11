rule UnionLink_Test_EICAR {
    meta:
        description = "Standard EICAR antivirus test string for end-to-end verification"
        severity = "block"
        category = "test"
    strings:
        $eicar = "X5O!P%@AP[4\\PZX54(P^)7CC)7}$EICAR-STANDARD-ANTIVIRUS-TEST-FILE!$H+H*" ascii
    condition:
        $eicar
}

rule UnionLink_MC_Fractureiser_Artifacts {
    meta:
        description = "Known Fractureiser Minecraft supply-chain malware stage artifacts"
        severity = "block"
        category = "minecraft_malware"
    strings:
        $a1 = "libWebGL64.jar" ascii nocase
        $a2 = "skyrage.de" ascii nocase
        $a3 = "85.217.144.130" ascii
        $a4 = "107.189.3.101" ascii
        $a5 = "files.skyrage" ascii nocase
    condition:
        any of them
}

rule UnionLink_MC_Token_Stealer_Webhook_Combo {
    meta:
        description = "Java class or script combining Minecraft credential paths with Discord webhook exfiltration"
        severity = "block"
        category = "minecraft_stealer"
    strings:
        $webhook1 = "discord.com/api/webhooks/" ascii nocase
        $webhook2 = "discordapp.com/api/webhooks/" ascii nocase
        $cred1 = "launcher_accounts.json" ascii nocase
        $cred2 = "launcher_msa_credentials.bin" ascii nocase
        $cred3 = "hmcl_accounts.json" ascii nocase
        $cred4 = "essential/microsoft_accounts.json" ascii nocase
        $cred5 = "feather/accounts.json" ascii nocase
    condition:
        filesize < 5MB and (any of ($webhook*)) and (any of ($cred*))
}
