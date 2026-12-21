# Last Colony 3D · Morgenrot V8

Acht Menschen, ein Zelt, zwölf Holz und siebzehn Portionen Nahrung. Legst du
zuerst einen Garten an oder schickst du die Wachen zum verlassenen Wagen?
Am ersten Abend kreist ein Versorgungsflugzeug über dem Tal. Ein Signal
bringt Vorräte, kann aber auch Infizierte anlocken.

![Das Lager am ersten Morgen mit acht Bewohnern und der Wahl zwischen Garten und Erkundung](docs/morgenlicht.png)

## Spiel starten

1. Lade das Repository als ZIP herunter und entpacke es vollständig oder klone es mit Git.
2. Öffne **Godot 4.7.2 Standard** und importiere [project.godot](project.godot) aus dem Hauptordner. Die 3D-Szene nutzt Forward+.
3. Warte, bis Godot die Ressourcen importiert hat. Starte das Projekt mit **F5** und wähle **Neues Lager gründen** oder **Mit Starthilfe**.

Die Hauptszene ist [camp.tscn](camp.tscn). Alle benötigten Texturen,
Soundeffekte und Musikstücke sind enthalten. Die Engine erhältst du separat
im [Godot-Archiv](https://godotengine.org/download/archive/).

## Windows-Start ohne Editor

Entpacke die Windows-x64-Version von Godot 4.7.2 in den Unterordner
`.tools\godot`. Die Datei `Godot_v4.7.2-stable_win64.exe` muss direkt
darin liegen.

| Datei | Funktion |
| --- | --- |
| [Play.cmd](Play.cmd) | Startet Morgenrot V8 |
| [Weiterspielen.cmd](Weiterspielen.cmd) | Lädt die jüngste spielbare Sicherung von V8 und pausiert |
| [LastColony3D-V7.cmd](LastColony3D-V7.cmd), [V6](LastColony3D-V6.cmd), [V5](LastColony3D-V5.cmd) | Öffnen frühere 3D-Versionen mit ihren eigenen Speicherplätzen |
| [LastColony3D-Demo.cmd](LastColony3D-Demo.cmd) | Zeigt die frühere 3D-Schauversion des Außenpostens |

Die Windows-Starter verwenden ein lokales Profil in
`.tools\demo3d-profile\LastColony3D`. Bei direktem Start über Godot liegt
es unter Windows in der Regel in `%APPDATA%\LastColony3D`. Beide Profile
sind getrennt. Git ignoriert lokale Spielstände, Sicherungen und Protokolle.

## Erste Schritte

| Taste | Aktion |
| --- | --- |
| Leertaste | Pause oder weiterspielen |
| WASD, Q und E, Mausrad | Kamera bewegen, drehen und zoomen |
| O und I | Zeltübersicht und Bewohner |
| K und Z | Karte öffnen oder zur nächsten Gefahr springen |
| F5 und F9 im Spiel | Speichern und laden |
| F4 | Musik und Geräusche einstellen |

Die [Spielanleitung](docs/Spielanleitung.md) erklärt den Aufbau, die
Versorgungsflüge, die Verteidigung und die Sicherungen.

## Projekt prüfen

Diese PowerShell-Befehle starten aus dem Projektordner eine V8-Kampagne
mit eigenem Testprofil und prüfen anschließend den Versorgungsflug.
Für die Konsolenausgabe wird auch die zweite EXE aus dem Godot-Archiv benötigt.

```powershell
$engine = ".\.tools\godot\Godot_v4.7.2-stable_win64_console.exe"
$oldProfile = $env:APPDATA
try {
    $env:APPDATA = Join-Path (Get-Location) ".tools\test-profile"
    New-Item -ItemType Directory -Force -Path "$env:APPDATA\LastColony3D" | Out-Null
    & $engine --headless --path . --editor --import --quit
    & $engine --headless --path . --script colony/test_frontier.gd -- --v8 --seed=731 --snapshots
    & $engine --headless --path . --script colony/test_airmail.gd
} finally {
    $env:APPDATA = $oldProfile
}
```

Die Simulation und ihre Tests liegen in [colony](colony/). Unter
[tools](tools/) findest du den längeren Testlauf mit Grafik und die
Python-Skripte zum Erzeugen der Musik. Zum Spielen ist Python entbehrlich.
