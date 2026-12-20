import QtQuick
import "../core"
import "../components"

// Settings > Update: is the new version signed, what that means for this computer, and (on request) how signatures
// work here. The check itself is scripts/verify-commit.sh, through update-check.sh.
Panel {
    id: root
    // checking | nix | clone (nothing downloaded yet) | none (the new version could not be read) | detached (no branch to compare with) |
    // good | unsigned | untrusted | error | off (scripts/verify-commit.sh)
    property string status: "none"
    property bool pending: false             // there is something to install (else it is about the version already there)
    property string signer: ""               // "<name> <key fingerprint>"
    property string reason: ""
    property string revision: ""

    readonly property bool bad: pending && ["unsigned", "untrusted", "error"].indexOf(status) >= 0
    readonly property string key: !pending && ["good", "unsigned", "untrusted"].indexOf(status) >= 0 ? status + "Now"
        : status === "error" && reason.indexOf("ssh-keygen") >= 0 ? "errorKeygen" : status
    readonly property string title: Labels.t("upSigT_" + key.replace("errorKeygen", "error"))
    readonly property string meaning: Labels.t("upSigM_" + key)
    readonly property var facts: [
        [Labels.t("upSigBy"), signer.split(" ")[0]],
        [Labels.t("upSigKey"), signer.split(" ")[1] || ""],
        [Labels.t("upSigVersion"), ["good", "unsigned", "untrusted", "error", "off"].indexOf(status) >= 0 ? revision.slice(0, 7) : ""]
    ]
    // on NixOS nothing is checked here: the paragraphs about what the check stops would be false
    readonly property var explain: status === "nix" ? ["upSigWhat1", "upSigWhatNix", "upSigWhat4"] : ["upSigWhat1", "upSigWhat2", "upSigWhat3", "upSigWhat4"]
    spacing: 10

    Row {
        width: parent.width; spacing: 10
        Txt {
            id: icon
            width: 18; horizontalAlignment: Text.AlignHCenter
            text: root.bad ? Theme.g(0xf071) : root.status === "good" ? Theme.glyph.lock : Theme.g(0xf05a)
            color: root.bad && Theme.nothing ? Theme.alert : root.bad || root.status === "good" ? Theme.white : Theme.grayMid
        }
        Column {
            width: parent.width - icon.width - parent.spacing; spacing: 4
            Txt { width: parent.width; text: root.title; color: Theme.white; wrapMode: Text.Wrap; elide: Text.ElideNone }
            Txt { width: parent.width; text: root.meaning; color: Theme.grayLight; font.pixelSize: Theme.small; font.bold: false; wrapMode: Text.Wrap; elide: Text.ElideNone }
        }
    }
    // the facts and the drawer's title start where the text above does
    Facts { visible: shown.length > 0; x: icon.width + 10; width: parent.width - x; items: root.facts }
    Drawer {
        x: -2; width: parent.width + 2
        title: Labels.t("upSigWhat")
        Repeater {
            model: root.explain
            delegate: Txt {
                required property string modelData
                x: 30; width: parent.width - 40; bottomPadding: 4
                text: Labels.t(modelData)
                color: Theme.grayLight; font.pixelSize: Theme.small; font.bold: false; wrapMode: Text.Wrap; elide: Text.ElideNone
            }
        }
    }
}
