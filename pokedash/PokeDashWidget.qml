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
    readonly property string activeSpriteUrl: RoamGen.PokeDashGenerator.spriteUrl(root.activeCritter.dexId, root.spriteStyle)

    // --- Offline sprite cache -------------------------------------------
    // Local-first: ~/.cache/pokedash/<dexId>-<style>.gif if present,
    // otherwise download it there (via .tmp + rename so a killed
    // download can't leave a corrupt file), otherwise remote URL.
    property string spriteSource: ""
    property int resolveToken: 0

    function resolveSprite() {
        var token = ++root.resolveToken
        var dexId = root.activeCritter.dexId
        var style = root.spriteStyle
        var url = root.activeSpriteUrl
        root.spriteSource = ""
        cacheProc.token = token
        cacheProc.command = ["sh", "-c",
            'dir="$HOME/.cache/pokedash"; file="$dir/$1-$2.gif"; ' +
            'if [ -s "$file" ]; then printf "file://%s" "$file"; exit 0; fi; ' +
            'mkdir -p "$dir" && curl -fsSL --max-time 15 -o "$file.tmp" "$3" ' +
            '&& mv "$file.tmp" "$file" && printf "file://%s" "$file" || printf "%s" "$3"',
            "pokedash-cache", String(dexId), style, url]
        cacheProc.running = true
    }

    Process {
        id: cacheProc
        property int token: 0
        stdout: StdioCollector {
            onStreamFinished: {
                // Ignore results for a critter/style we've moved on from.
                if (cacheProc.token === root.resolveToken)
                    root.spriteSource = text.trim()
            }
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
