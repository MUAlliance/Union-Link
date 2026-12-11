rule UnionLink_Pack_Embedded_PE_Binary {
    meta:
        description = "Windows PE executable or DLL detected inside modpack content"
        severity = "warn"
        category = "suspicious_binary"
    strings:
        $mz = "MZ"
        $pe = "PE\x00\x00"
    condition:
        $mz at 0 and $pe in (0..1024)
}

rule UnionLink_Pack_Suspicious_Script_Downloader {
    meta:
        description = "Shell or PowerShell script containing remote download and execution primitives"
        severity = "warn"
        category = "suspicious_script"
    strings:
        $ps1 = "Invoke-WebRequest" ascii nocase
        $ps2 = "DownloadString" ascii nocase
        $ps3 = "Invoke-Expression" ascii nocase
        $ps4 = "FromBase64String" ascii nocase
        $ps5 = "-EncodedCommand" ascii nocase
        $sh1 = "curl " ascii nocase
        $sh2 = "wget " ascii nocase
        $sh3 = "| sh" ascii nocase
        $sh4 = "| bash" ascii nocase
    condition:
        filesize < 2MB and (
            (($ps1 or $ps2) and ($ps3 or $ps4 or $ps5)) or
            (($sh1 or $sh2) and ($sh3 or $sh4))
        )
}

rule UnionLink_MC_Java_Remote_ClassLoader_Exec {
    meta:
        description = "Java bytecode combining remote URLClassLoader and Runtime process execution"
        severity = "warn"
        category = "heuristic_java"
    strings:
        $cafe = { CA FE BA BE }
        $url_loader = "java/net/URLClassLoader" ascii
        $url = "java/net/URL" ascii
        $runtime = "java/lang/Runtime" ascii
        $exec = "exec" ascii
    condition:
        $cafe at 0 and filesize < 2MB and $url_loader and $url and $runtime and $exec
}
