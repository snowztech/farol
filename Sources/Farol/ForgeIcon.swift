import AppKit
import FarolCore
import SwiftUI

/// GitHub's, GitLab's, Jira's and Linear's marks, and the coding agents', drawn in the color of the text around them so they sit in any theme.
struct ForgeIcon: View {
    private let image: NSImage
    private let size: CGFloat

    init(kind: Forge.Kind, size: CGFloat = 12) {
        image = kind == .github ? Self.github : Self.gitlab
        self.size = size
    }

    /// The mark of where a ticket comes from.
    init(source: Ticket.Source, size: CGFloat = 12) {
        image = switch source {
        case .github: Self.github
        case .gitlab: Self.gitlab
        case .jira: Self.jira
        case .linear: Self.linear
        }
        self.size = size
    }

    init(agent: AgentFolder.Kind, size: CGFloat = 12) {
        image = switch agent {
        case .claude: Self.claude
        case .codex: Self.openai
        case .opencode: Self.opencode
        case .pi: Self.pi
        case .copilot: Self.copilot
        case .agy: Self.antigravity
        }
        self.size = size
    }

    var body: some View {
        Image(nsImage: image)
            .renderingMode(.template)
            .resizable()
            .frame(width: size, height: size)
    }

    // Kept as SVG text rather than image files, so a few small marks don't need the bundle to carry resources.
    private static let github = mark(viewBox: 16, path: "M8 0c4.42 0 8 3.58 8 8a8.013 8.013 0 0 1-5.45 7.59c-.4.08-.55-.17-.55-.38 0-.27.01-1.13.01-2.2 0-.75-.25-1.23-.54-1.48 1.78-.2 3.65-.88 3.65-3.95 0-.88-.31-1.59-.82-2.15.08-.2.36-1.02-.08-2.12 0 0-.67-.22-2.2.82-.64-.18-1.32-.27-2-.27-.68 0-1.36.09-2 .27-1.53-1.03-2.2-.82-2.2-.82-.44 1.1-.16 1.92-.08 2.12-.51.56-.82 1.28-.82 2.15 0 3.06 1.86 3.75 3.64 3.95-.23.2-.44.55-.51 1.07-.46.21-1.61.55-2.33-.66-.15-.24-.6-.83-1.23-.82-.67.01-.27.38.01.53.34.19.73.9.82 1.13.16.45.68 1.31 2.69.94 0 .67.01 1.3.01 1.49 0 .21-.15.45-.55.38A7.995 7.995 0 0 1 0 8c0-4.42 3.58-8 8-8Z")
    private static let gitlab = mark(viewBox: 24, path: "m23.6004 9.5927-.0337-.0862L20.3.9814a.851.851 0 0 0-.3362-.405.8748.8748 0 0 0-.9997.0539.8748.8748 0 0 0-.29.4399l-2.2055 6.748H7.5375l-2.2057-6.748a.8573.8573 0 0 0-.29-.4412.8748.8748 0 0 0-.9997-.0537.8585.8585 0 0 0-.3362.4049L.4332 9.5015l-.0325.0862a6.0657 6.0657 0 0 0 2.0119 7.0105l.0113.0087.03.0213 4.976 3.7264 2.462 1.8633 1.4995 1.1321a1.0085 1.0085 0 0 0 1.2197 0l1.4995-1.1321 2.4619-1.8633 5.006-3.7489.0125-.01a6.0682 6.0682 0 0 0 2.0094-7.003z")
    private static let jira = mark(viewBox: 24, path: "M11.571 11.513H0a5.218 5.218 0 0 0 5.232 5.215h2.13v2.057A5.215 5.215 0 0 0 12.575 24V12.518a1.005 1.005 0 0 0-1.005-1.005zm5.723-5.756H5.736a5.215 5.215 0 0 0 5.215 5.214h2.129v2.058a5.218 5.218 0 0 0 5.215 5.214V6.758a1.001 1.001 0 0 0-1.001-1.001zM23.013 0H11.455a5.215 5.215 0 0 0 5.215 5.215h2.129v2.057A5.215 5.215 0 0 0 24 12.483V1.005A1.001 1.001 0 0 0 23.013 0Z")
    private static let linear = mark(viewBox: 24, path: "M2.886 4.18A11.982 11.982 0 0 1 11.99 0C18.624 0 24 5.376 24 12.009c0 3.64-1.62 6.903-4.18 9.105L2.887 4.18ZM1.817 5.626l16.556 16.556c-.524.33-1.075.62-1.65.866L.951 7.277c.247-.575.537-1.126.866-1.65ZM.322 9.163l14.515 14.515c-.71.172-1.443.282-2.195.322L0 11.358a12 12 0 0 1 .322-2.195Zm-.17 4.862 9.823 9.824a12.02 12.02 0 0 1-9.824-9.824Z")
    private static let claude = mark(viewBox: 24, path: "m4.7144 15.9555 4.7174-2.6471.079-.2307-.079-.1275h-.2307l-.7893-.0486-2.6956-.0729-2.3375-.0971-2.2646-.1214-.5707-.1215-.5343-.7042.0546-.3522.4797-.3218.686.0608 1.5179.1032 2.2767.1578 1.6514.0972 2.4468.255h.3886l.0546-.1579-.1336-.0971-.1032-.0972L6.973 9.8356l-2.55-1.6879-1.3356-.9714-.7225-.4918-.3643-.4614-.1578-1.0078.6557-.7225.8803.0607.2246.0607.8925.686 1.9064 1.4754 2.4893 1.8336.3643.3035.1457-.1032.0182-.0728-.164-.2733-1.3539-2.4467-1.445-2.4893-.6435-1.032-.17-.6194c-.0607-.255-.1032-.4674-.1032-.7285L6.287.1335 6.6997 0l.9957.1336.419.3642.6192 1.4147 1.0018 2.2282 1.5543 3.0296.4553.8985.2429.8318.091.255h.1579v-.1457l.1275-1.706.2368-2.0947.2307-2.6957.0789-.7589.3764-.9107.7468-.4918.5828.2793.4797.686-.0668.4433-.2853 1.8517-.5586 2.9021-.3643 1.9429h.2125l.2429-.2429.9835-1.3053 1.6514-2.0643.7286-.8196.85-.9046.5464-.4311h1.0321l.759 1.1293-.34 1.1657-1.0625 1.3478-.8804 1.1414-1.2628 1.7-.7893 1.36.0729.1093.1882-.0183 2.8535-.607 1.5421-.2794 1.8396-.3157.8318.3886.091.3946-.3278.8075-1.967.4857-2.3072.4614-3.4364.8136-.0425.0304.0486.0607 1.5482.1457.6618.0364h1.621l3.0175.2247.7892.522.4736.6376-.079.4857-1.2142.6193-1.6393-.3886-3.825-.9107-1.3113-.3279h-.1822v.1093l1.0929 1.0686 2.0035 1.8092 2.5075 2.3314.1275.5768-.3218.4554-.34-.0486-2.2039-1.6575-.85-.7468-1.9246-1.621h-.1275v.17l.4432.6496 2.3436 3.5214.1214 1.0807-.17.3521-.6071.2125-.6679-.1214-1.3721-1.9246L14.38 17.959l-1.1414-1.9428-.1397.079-.674 7.2552-.3156.3703-.7286.2793-.6071-.4614-.3218-.7468.3218-1.4753.3886-1.9246.3157-1.53.2853-1.9004.17-.6314-.0121-.0425-.1397.0182-1.4328 1.9672-2.1796 2.9446-1.7243 1.8456-.4128.164-.7164-.3704.0667-.6618.4008-.5889 2.386-3.0357 1.4389-1.882.929-1.0868-.0062-.1579h-.0546l-6.3385 4.1164-1.1293.1457-.4857-.4554.0608-.7467.2307-.2429 1.9064-1.3114Z")
    private static let openai = mark(viewBox: 24, path: "M22.2819 9.8211a5.9847 5.9847 0 0 0-.5157-4.9108 6.0462 6.0462 0 0 0-6.5098-2.9A6.0651 6.0651 0 0 0 4.9807 4.1818a5.9847 5.9847 0 0 0-3.9977 2.9 6.0462 6.0462 0 0 0 .7427 7.0966 5.98 5.98 0 0 0 .511 4.9107 6.051 6.051 0 0 0 6.5146 2.9001A5.9847 5.9847 0 0 0 13.2599 24a6.0557 6.0557 0 0 0 5.7718-4.2058 5.9894 5.9894 0 0 0 3.9977-2.9001 6.0557 6.0557 0 0 0-.7475-7.0729zm-9.022 12.6081a4.4755 4.4755 0 0 1-2.8764-1.0408l.1419-.0804 4.7783-2.7582a.7948.7948 0 0 0 .3927-.6813v-6.7369l2.02 1.1686a.071.071 0 0 1 .038.052v5.5826a4.504 4.504 0 0 1-4.4945 4.4944zm-9.6607-4.1254a4.4708 4.4708 0 0 1-.5346-3.0137l.142.0852 4.783 2.7582a.7712.7712 0 0 0 .7806 0l5.8428-3.3685v2.3324a.0804.0804 0 0 1-.0332.0615L9.74 19.9502a4.4992 4.4992 0 0 1-6.1408-1.6464zM2.3408 7.8956a4.485 4.485 0 0 1 2.3655-1.9728V11.6a.7664.7664 0 0 0 .3879.6765l5.8144 3.3543-2.0201 1.1685a.0757.0757 0 0 1-.071 0l-4.8303-2.7865A4.504 4.504 0 0 1 2.3408 7.872zm16.5963 3.8558L13.1038 8.364 15.1192 7.2a.0757.0757 0 0 1 .071 0l4.8303 2.7913a4.4944 4.4944 0 0 1-.6765 8.1042v-5.6772a.79.79 0 0 0-.407-.667zm2.0107-3.0231l-.142-.0852-4.7735-2.7818a.7759.7759 0 0 0-.7854 0L9.409 9.2297V6.8974a.0662.0662 0 0 1 .0284-.0615l4.8303-2.7866a4.4992 4.4992 0 0 1 6.6802 4.66zM8.3065 12.863l-2.02-1.1638a.0804.0804 0 0 1-.038-.0567V6.0742a4.4992 4.4992 0 0 1 7.3757-3.4537l-.142.0805L8.704 5.459a.7948.7948 0 0 0-.3927.6813zm1.0976-2.3654l2.602-1.4998 2.6069 1.4998v2.9994l-2.5974 1.4997-2.6067-1.4997Z")

    // OpenCode's square within a square, drawn here rather than copied.
    private static let opencode = mark(viewBox: 24, path: "M4 2h16v20H4zM8 6v12h8V6z")
    // Pi's own mark, from the favicon at pi.dev.
    private static let antigravity = mark(viewBox: 24, path: "M21.751 22.607c1.34 1.005 3.35.335 1.508-1.508C17.73 15.74 18.904 1 12.037 1 5.17 1 6.342 15.74.815 21.1c-2.01 2.009.167 2.511 1.507 1.506 5.192-3.517 4.857-9.714 9.715-9.714 4.857 0 4.522 6.197 9.714 9.715z")
    private static let copilot = mark(viewBox: 16, path: "M7.998 15.035c-4.562 0-7.873-2.914-7.998-3.749V9.338c.085-.628.677-1.686 1.588-2.065.013-.07.024-.143.036-.218.029-.183.06-.384.126-.612-.201-.508-.254-1.084-.254-1.656 0-.87.128-1.769.693-2.484.579-.733 1.494-1.124 2.724-1.261 1.206-.134 2.262.034 2.944.765.05.053.096.108.139.165.044-.057.094-.112.143-.165.682-.731 1.738-.899 2.944-.765 1.23.137 2.145.528 2.724 1.261.566.715.693 1.614.693 2.484 0 .572-.053 1.148-.254 1.656.066.228.098.429.126.612.012.076.024.148.037.218.924.385 1.522 1.471 1.591 2.095v1.872c0 .766-3.351 3.795-8.002 3.795Zm0-1.485c2.28 0 4.584-1.11 5.002-1.433V7.862l-.023-.116c-.49.21-1.075.291-1.727.291-1.146 0-2.059-.327-2.71-.991A3.222 3.222 0 0 1 8 6.303a3.24 3.24 0 0 1-.544.743c-.65.664-1.563.991-2.71.991-.652 0-1.236-.081-1.727-.291l-.023.116v4.255c.419.323 2.722 1.433 5.002 1.433ZM6.762 2.83c-.193-.206-.637-.413-1.682-.297-1.019.113-1.479.404-1.713.7-.247.312-.369.789-.369 1.554 0 .793.129 1.171.308 1.371.162.181.519.379 1.442.379.853 0 1.339-.235 1.638-.54.315-.322.527-.827.617-1.553.117-.935-.037-1.395-.241-1.614Zm4.155-.297c-1.044-.116-1.488.091-1.681.297-.204.219-.359.679-.242 1.614.091.726.303 1.231.618 1.553.299.305.784.54 1.638.54.922 0 1.28-.198 1.442-.379.179-.2.308-.578.308-1.371 0-.765-.123-1.242-.37-1.554-.233-.296-.693-.587-1.713-.7Z M6.25 9.037a.75.75 0 0 1 .75.75v1.501a.75.75 0 0 1-1.5 0V9.787a.75.75 0 0 1 .75-.75Zm4.25.75v1.501a.75.75 0 0 1-1.5 0V9.787a.75.75 0 0 1 1.5 0Z")
    private static let pi = mark(viewBox: 560, path: "M420 280H280V140H0V0H420V280ZM560 560H420V280H560V560ZM140 560H0V140H140V280H280V420H140V560Z")

    /// Each maker's own color, so the tile is known at a glance. The ones whose mark is black and white get graphite.
    static func color(agent: AgentFolder.Kind) -> Color {
        agent == .claude ? Color(red: 0.85, green: 0.47, blue: 0.34) : graphite
    }

    static func color(kind: Forge.Kind) -> Color {
        kind == .github ? graphite : Color(red: 0.99, green: 0.43, blue: 0.15)
    }

    static let jiraBlue = Color(red: 0.15, green: 0.52, blue: 1)
    static let linearIndigo = Color(red: 0.37, green: 0.42, blue: 0.82)
    static let graphite = Color(white: 0.32)

    private static func mark(viewBox: Int, path: String) -> NSImage {
        let svg = "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 \(viewBox) \(viewBox)\"><path d=\"\(path)\"/></svg>"
        let image = NSImage(data: Data(svg.utf8)) ?? NSImage()
        image.isTemplate = true
        return image
    }
}

/// A white mark on a small rounded tile of color, for the sections of Settings and the tools Farol works with.
/// Color on a tile says which thing it is. In the sidebar, color only ever says an agent's status.
struct Tile<Glyph: View>: View {
    let color: Color
    var size: CGFloat = 20
    @ViewBuilder let glyph: Glyph

    var body: some View {
        glyph
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(color.gradient, in: RoundedRectangle(cornerRadius: size > 22 ? 8 : 6, style: .continuous))
    }
}

/// A tool's mark on its tile, in the tool's own color.
struct ToolTile: View {
    private let icon: ForgeIcon?
    /// A language's mark instead, from the file icons, for a language server's row.
    private var file: String?
    /// A symbol instead, for an agent added by its command, which has no mark of its own.
    private var symbol: String?
    private let color: Color
    private let size: CGFloat

    init(agent: AgentFolder.Kind, size: CGFloat = 20) {
        (icon, color, self.size) = (ForgeIcon(agent: agent, size: size * 0.6), ForgeIcon.color(agent: agent), size)
    }

    init(choice: AgentChoice, size: CGFloat = 20) {
        self.size = size
        if let kind = choice.kind {
            (icon, color) = (ForgeIcon(agent: kind, size: size * 0.6), ForgeIcon.color(agent: kind))
        } else {
            (icon, symbol, color) = (nil, "terminal", ForgeIcon.graphite)
        }
    }

    init(kind: Forge.Kind, size: CGFloat = 20) {
        (icon, color, self.size) = (ForgeIcon(kind: kind, size: size * 0.6), ForgeIcon.color(kind: kind), size)
    }

    init(jira size: CGFloat = 20) {
        (icon, color, self.size) = (ForgeIcon(source: .jira, size: size * 0.55), ForgeIcon.jiraBlue, size)
    }

    init(linear size: CGFloat = 20) {
        (icon, color, self.size) = (ForgeIcon(source: .linear, size: size * 0.55), ForgeIcon.linearIndigo, size)
    }

    /// A language on its own color, like Go's cyan, with the mark its files carry in the files panel.
    init(file path: String, color: Color, size: CGFloat = 20) {
        (icon, file, self.color, self.size) = (nil, path, color, size)
    }

    var body: some View {
        Tile(color: color, size: size) {
            if let file {
                FileIcon(path: file, size: size * 1.05, fit: size * 0.72).font(.system(size: size * 0.5, weight: .semibold))
            } else if let symbol {
                Image(systemName: symbol).font(.system(size: size * 0.45, weight: .semibold))
            } else {
                icon
            }
        }
    }
}

extension ToolTile {
    /// The tile drawn as an image, for a native menu, which shows images but not SwiftUI views.
    @MainActor static func menuImage(agent: AgentFolder.Kind) -> NSImage? {
        let renderer = ImageRenderer(content: ToolTile(agent: agent, size: 16))
        renderer.scale = NSScreen.main?.backingScaleFactor ?? 2
        return renderer.nsImage
    }

    /// Where a ticket comes from, on the same tile as the tool in Settings.
    init(source: Ticket.Source, size: CGFloat = 20) {
        switch source {
        case .github: self.init(kind: .github, size: size)
        case .gitlab: self.init(kind: .gitlab, size: size)
        case .jira: self.init(jira: size)
        case .linear: self.init(linear: size)
        }
    }
}
