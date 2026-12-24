import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Services
import qs.Modules.Plugins
import "PokeDashGenerator.js" as RoamGen

DesktopPluginComponent {
    id: root

    minWidth: 64
    minHeight: 64

    property real spriteScale: (pluginData.spriteScale ?? 100) / 100
    property string backgroundStyle: pluginData.backgroundStyle ?? "transparent"
    property string selectedCritter: pluginData.selectedCritter ?? RoamGen.PokeDashGenerator.defaultRoster[0].name
    property string spriteStyle: pluginData.spriteStyle ?? "normal"

    readonly property color bgColor: {
        if (backgroundStyle === "dms") return Theme.surfaceContainer
        if (backgroundStyle === "glass") return Qt.rgba(0, 0, 0, 0.15)
        return "transparent"
    }

    readonly property var roster: RoamGen.PokeDashGenerator.defaultRoster
    readonly property var activeCritter: RoamGen.PokeDashGenerator.getByName(root.selectedCritter, root.roster)

    // --- Offline sprite cache -------------------------------------------
    // Local-first: ~/.cache/pokedash/<dexId>-<style>.gif if present,
    // otherwise download it there (via .tmp + rename so a killed
    // download can't leave a corrupt file), otherwise remote URL.
    // Each resolve gets its own Process so a slow download for a previous
    // critter can never be attributed to the current one.
    property string spriteSource: ""
    property int resolveToken: 0

    function resolveSprite() {
        var token = ++root.resolveToken
        var dexId = root.activeCritter.dexId
        var style = root.spriteStyle
        // Derive from dexId/style directly: activeSpriteUrl's binding may
        // still hold the previous critter inside onActiveCritterChanged.
        var url = RoamGen.PokeDashGenerator.spriteUrl(dexId, style)
        root.spriteSource = ""
        var proc = spriteProcComponent.createObject(root, {
            token: token,
            command: ["sh", "-c",
                'dir="$HOME/.cache/pokedash"; file="$dir/$1-$2.gif"; tmp="$file.tmp.$$"; ' +
                'if [ -s "$file" ]; then printf "file://%s" "$file"; exit 0; fi; ' +
                'mkdir -p "$dir" && curl -fsSL --max-time 15 -o "$tmp" "$3" ' +
                '&& mv "$tmp" "$file" && printf "file://%s" "$file" ' +
                '|| { rm -f "$tmp"; printf "%s" "$3"; }',
                "pokedash-cache", String(dexId), style, url]
        })
        proc.running = true
    }

    Component {
        id: spriteProcComponent
        Process {
            id: proc
            property int token: 0
            stdout: StdioCollector {
                onStreamFinished: {
                    if (proc.token === root.resolveToken)
                        root.spriteSource = text.trim()
                }
            }
            onExited: Qt.callLater(proc.destroy)
        }
    }

    onActiveCritterChanged: resolveSprite()
    onSpriteStyleChanged: resolveSprite()
    Component.onCompleted: resolveSprite()
    // --------------------------------------------------------------------

    Rectangle {
        anchors.fill: parent
        radius: Theme.cornerRadius
        color: root.bgColor
        border.color: backgroundStyle === "glass" ? Qt.rgba(255, 255, 255, 0.1) : "transparent"
        border.width: backgroundStyle === "glass" ? 1 : 0
    }

    Item {
        id: stage
        anchors.fill: parent

        Item {
            id: critter
            anchors.centerIn: parent
            width: root.activeCritter.frameW * 2 * root.spriteScale
            height: root.activeCritter.frameH * 2 * root.spriteScale

            // --- Static single/multi-frame sprite sheet, idle stance only ---
            // (kept for any future non-animated source; current roster is all GIFs)
            Image {
                id: frameView
                anchors.fill: parent
                visible: !root.activeCritter.animated
                source: root.activeCritter.animated ? "" : root.spriteSource
                fillMode: Image.Pad
                sourceClipRect: Qt.rect(frameIndex * root.activeCritter.frameW, 0, root.activeCritter.frameW, root.activeCritter.frameH)
                property int frameIndex: 0
                SequentialAnimation on frameIndex {
                    loops: Animation.Infinite
                    running: !root.activeCritter.animated
                    PauseAnimation { duration: 200 }
                    ScriptAction { script: frameView.frameIndex = (frameView.frameIndex + 1) % Math.max(1, root.activeCritter.frames ?? 1) }
                }
            }

            // --- Animated GIF source (idle/stance animation baked into the file) ---
            AnimatedImage {
                id: gifView
                anchors.fill: parent
                visible: root.activeCritter.animated
                source: root.activeCritter.animated ? root.spriteSource : ""
            }
        }
    }
}
