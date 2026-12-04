import QtQuick
import QtQuick.Shapes
import "../theme"
import "../services"

// The one frame of the three top-bar capsules (Notch, Time, Quick Settings).
//
// Every part follows a single number, `progress` (0 = floating pill, 1 = attached panel),
// so the shape morphs in one piece: the ears grow out of the body, the corners square off
// at the top and the pill outline hands over to the attached outline — all on the same
// frame. The capsules cast no shadow, folded or open. (Before, the ears, outline, border and shadow switched on
// a boolean and popped while the size was still animating, and the corner animation ran
// on a different duration than the size.)
Item {
    id: root

    property bool isExpanded: false
    // 0 → 1, driven by the capsule's own animated expandProgress.
    property real progress: isExpanded ? 1 : 0
    property real currentWidth: 200
    property real currentHeight: 44
    property real compactHeight: Theme.topBarCapsuleHeight
    property real earRadius: 18
    property real bottomRadius: Theme.notchRadiusWindow
    property bool clipContent: true
    // false = the open panel floats below the screen edge: no ears, all four corners
    // rounded, the outline all round (instead of hanging from the top edge).
    property bool attached: true

    readonly property alias body: notchBody
    default property alias content: bodyContent.data

    readonly property real p: Math.max(0, Math.min(1, progress))
    readonly property real ear: root.attached ? root.earRadius * root.p : 0   // live ear width
    readonly property real compactRadius: root.compactHeight / 2

    implicitWidth: Math.round(currentWidth + 2 * ear)
    implicitHeight: Math.round(currentHeight + 8 * p)

    // ── Concave ears joining the screen edge; they grow with progress.
    Shape {
        anchors.top: notchBody.top
        anchors.right: notchBody.left
        width: root.ear
        height: root.ear
        visible: root.ear > 0.5
        z: 1
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            fillColor: notchBody.color
            strokeColor: "transparent"
            startX: 0
            startY: 0
            PathLine { x: root.ear; y: 0 }
            PathLine { x: root.ear; y: root.ear }
            PathArc { x: 0; y: 0; radiusX: root.ear; radiusY: root.ear; direction: PathArc.Counterclockwise }
        }
    }

    Shape {
        anchors.top: notchBody.top
        anchors.left: notchBody.right
        width: root.ear
        height: root.ear
        visible: root.ear > 0.5
        z: 1
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            fillColor: notchBody.color
            strokeColor: "transparent"
            startX: 0
            startY: 0
            PathLine { x: root.ear; y: 0 }
            PathArc { x: 0; y: root.ear; radiusX: root.ear; radiusY: root.ear; direction: PathArc.Counterclockwise }
            PathLine { x: 0; y: 0 }
        }
    }

    // ── Attached outline: one continuous stroke (left ear → sides → bottom → right ear),
    // never along the screen edge. It fades in as the pill outline fades out.
    Shape {
        id: attachedOutline
        visible: root.attached && opacity > 0.01
        opacity: Math.max(0, (root.p - 0.3) / 0.7)
        z: 3
        preferredRendererType: Shape.CurveRenderer
        readonly property real er: root.ear
        readonly property real bx: notchBody.x
        readonly property real bw: notchBody.width
        readonly property real bh: notchBody.height
        readonly property real br: notchBody.bottomLeftRadius

        ShapePath {
            strokeColor: Theme.capsuleBorder
            strokeWidth: 1
            fillColor: "transparent"
            joinStyle: ShapePath.RoundJoin
            startX: attachedOutline.bx - attachedOutline.er
            startY: 0.5
            PathArc {
                x: attachedOutline.bx + 0.5; y: attachedOutline.er
                radiusX: attachedOutline.er; radiusY: attachedOutline.er
                direction: PathArc.Clockwise
            }
            PathLine { x: attachedOutline.bx + 0.5; y: attachedOutline.bh - attachedOutline.br }
            PathArc {
                x: attachedOutline.bx + attachedOutline.br; y: attachedOutline.bh - 0.5
                radiusX: attachedOutline.br; radiusY: attachedOutline.br
                direction: PathArc.Counterclockwise
            }
            PathLine { x: attachedOutline.bx + attachedOutline.bw - attachedOutline.br; y: attachedOutline.bh - 0.5 }
            PathArc {
                x: attachedOutline.bx + attachedOutline.bw - 0.5; y: attachedOutline.bh - attachedOutline.br
                radiusX: attachedOutline.br; radiusY: attachedOutline.br
                direction: PathArc.Counterclockwise
            }
            PathLine { x: attachedOutline.bx + attachedOutline.bw - 0.5; y: attachedOutline.er }
            PathArc {
                x: attachedOutline.bx + attachedOutline.bw + attachedOutline.er; y: 0.5
                radiusX: attachedOutline.er; radiusY: attachedOutline.er
                direction: PathArc.Clockwise
            }
        }
    }

    // ── Body
    // The fill and the 1 px outline are drawn with Qt's curve renderer, which works out the
    // exact pixel coverage of each curve: the round ends stay smooth on a 1× screen instead
    // of the stepped, uneven rim a Rectangle border leaves on its corners. Size and position
    // are whole pixels so the text and icons inside never land between two pixels (blur).
    Item {
        id: notchBody
        anchors.top: parent.top
        x: Math.round((root.width - width) / 2)
        width: Math.round(root.currentWidth)
        height: Math.round(root.currentHeight)
        clip: root.clipContent
        z: 2

        property color color: Theme.capsuleFill
        Behavior on color { ColorAnimation { duration: Theme.motionThemeFade; easing.type: Theme.easingTheme } }
        // Pill outline, fading out while the attached outline fades in.
        readonly property color borderColor: root.attached
            ? Qt.alpha(Theme.capsuleBorder, Theme.capsuleBorder.a * Math.max(0, 1 - root.p / 0.7))
            : Theme.capsuleBorder
        readonly property bool hasBorder: (!root.attached || root.p < 0.7) && borderColor.a > 0.003

        readonly property real bottomLeftRadius: Math.round(root.compactRadius + (root.bottomRadius - root.compactRadius) * root.p)
        readonly property real bottomRightRadius: bottomLeftRadius
        readonly property real topLeftRadius: root.attached ? Math.round(root.compactRadius * (1 - root.p)) : bottomLeftRadius
        readonly property real topRightRadius: topLeftRadius

        Shape {
            id: bodyShape
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            // Fill, 1 px inside the outline so the outline sits on what is behind the
            // capsule, as a Rectangle border does.
            ShapePath {
                fillColor: notchBody.color
                strokeColor: "transparent"
                strokeWidth: -1
                PathRectangle {
                    readonly property real inset: notchBody.hasBorder ? 1 : 0
                    x: inset; y: inset
                    width: Math.max(0, notchBody.width - 2 * inset)
                    height: Math.max(0, notchBody.height - 2 * inset)
                    topLeftRadius: Math.max(0, notchBody.topLeftRadius - inset)
                    topRightRadius: Math.max(0, notchBody.topRightRadius - inset)
                    bottomLeftRadius: Math.max(0, notchBody.bottomLeftRadius - inset)
                    bottomRightRadius: Math.max(0, notchBody.bottomRightRadius - inset)
                }
            }

            // Outline, centred half a pixel in so it covers exactly the outer pixel row.
            ShapePath {
                fillColor: "transparent"
                strokeColor: notchBody.hasBorder ? notchBody.borderColor : "transparent"
                strokeWidth: notchBody.hasBorder ? 1 : -1
                PathRectangle {
                    x: 0.5; y: 0.5
                    width: Math.max(0, notchBody.width - 1)
                    height: Math.max(0, notchBody.height - 1)
                    topLeftRadius: Math.max(0, notchBody.topLeftRadius - 0.5)
                    topRightRadius: Math.max(0, notchBody.topRightRadius - 0.5)
                    bottomLeftRadius: Math.max(0, notchBody.bottomLeftRadius - 0.5)
                    bottomRightRadius: Math.max(0, notchBody.bottomRightRadius - 0.5)
                }
            }
        }

        Item {
            id: bodyContent
            anchors.fill: parent
            LayoutMirroring.enabled: I18n.isRTL
            LayoutMirroring.childrenInherit: true
        }
    }
}
