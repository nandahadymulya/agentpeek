import AppKit

// Trademarks of their owners; sources are in CONTRIBUTING.md.
enum Logo {
    static func image(_ service: Service) -> NSImage {
        let image = NSImage(data: data(service)) ?? NSImage()
        image.isTemplate = true
        return image
    }

    private static func svg(_ viewBox: String, _ path: String) -> Data {
        Data(#"<svg viewBox="\#(viewBox)" xmlns="http://www.w3.org/2000/svg"><path d="\#(path)"/></svg>"#.utf8)
    }

    private static func data(_ service: Service) -> Data {
        switch service {
        case .claude: Data(base64Encoded: claude, options: .ignoreUnknownCharacters) ?? Data()
        case .codex:
            svg(
                "0 0 24 24",
                """
                M22.2819 9.8211a5.9847 5.9847 0 0 0-.5157-4.9108 6.0462 6.0462 0 0 0-6.5098-2.9A6.0651 6.0651 0 0 0 4.9807 4.1\
                818a5.9847 5.9847 0 0 0-3.9977 2.9 6.0462 6.0462 0 0 0 .7427 7.0966 5.98 5.98 0 0 0 .511 4.9107 6.051 6.051 0 \
                0 0 6.5146 2.9001A5.9847 5.9847 0 0 0 13.2599 24a6.0557 6.0557 0 0 0 5.7718-4.2058 5.9894 5.9894 0 0 0 3.9977-\
                2.9001 6.0557 6.0557 0 0 0-.7475-7.0729zm-9.022 12.6081a4.4755 4.4755 0 0 1-2.8764-1.0408l.1419-.0804 4.7783-2\
                .7582a.7948.7948 0 0 0 .3927-.6813v-6.7369l2.02 1.1686a.071.071 0 0 1 .038.052v5.5826a4.504 4.504 0 0 1-4.4945\
                 4.4944zm-9.6607-4.1254a4.4708 4.4708 0 0 1-.5346-3.0137l.142.0852 4.783 2.7582a.7712.7712 0 0 0 .7806 0l5.842\
                8-3.3685v2.3324a.0804.0804 0 0 1-.0332.0615L9.74 19.9502a4.4992 4.4992 0 0 1-6.1408-1.6464zM2.3408 7.8956a4.48\
                5 4.485 0 0 1 2.3655-1.9728V11.6a.7664.7664 0 0 0 .3879.6765l5.8144 3.3543-2.0201 1.1685a.0757.0757 0 0 1-.071\
                 0l-4.8303-2.7865A4.504 4.504 0 0 1 2.3408 7.872zm16.5963 3.8558L13.1038 8.364 15.1192 7.2a.0757.0757 0 0 1 .0\
                71 0l4.8303 2.7913a4.4944 4.4944 0 0 1-.6765 8.1042v-5.6772a.79.79 0 0 0-.407-.667zm2.0107-3.0231l-.142-.0852-\
                4.7735-2.7818a.7759.7759 0 0 0-.7854 0L9.409 9.2297V6.8974a.0662.0662 0 0 1 .0284-.0615l4.8303-2.7866a4.4992 4\
                .4992 0 0 1 6.6802 4.66zM8.3065 12.863l-2.02-1.1638a.0804.0804 0 0 1-.038-.0567V6.0742a4.4992 4.4992 0 0 1 7.3\
                757-3.4537l-.142.0805L8.704 5.459a.7948.7948 0 0 0-.3927.6813zm1.0976-2.3654l2.602-1.4998 2.6069 1.4998v2.9994\
                l-2.5974 1.4997-2.6067-1.4997Z
                """)
        case .agy:
            svg(
                "0 0 24 24",
                """
                M11.04 19.32Q12 21.51 12 24q0-2.49.93-4.68.96-2.19 2.58-3.81t3.81-2.55Q21.51 12 24 12q-2.49 0-4.68-.93a12.3 12\
                .3 0 0 1-3.81-2.58 12.3 12.3 0 0 1-2.58-3.81Q12 2.49 12 0q0 2.49-.96 4.68-.93 2.19-2.55 3.81a12.3 12.3 0 0 1-3\
                .81 2.58Q2.49 12 0 12q2.49 0 4.68.96 2.19.93 3.81 2.55t2.55 3.81
                """)
        case .grok:
            svg(
                "56 56 400 400",
                """
                M210.484 312.759L343.465 210.383C349.984 205.364 359.302 207.322 362.408 215.117C378.758 256.231 371.454 305.6\
                4 338.925 339.563C306.397 373.487 261.137 380.927 219.768 363.983L174.577 385.803C239.394 432.008 318.104 420.\
                581 367.289 369.251C406.303 328.564 418.386 273.104 407.088 223.091L407.19 223.198C390.807 149.726 411.218 120\
                .359 453.03 60.3072C454.02 58.8833 455.01 57.4595 456 56L400.978 113.382V113.204L210.45 312.794ZM183.042 337.6\
                41C136.519 291.294 144.54 219.567 184.236 178.203C213.59 147.59 261.683 135.096 303.666 153.464L348.755 131.75\
                C340.632 125.627 330.221 119.042 318.275 114.414C264.277 91.2407 199.63 102.774 155.735 148.516C113.513 192.54\
                9 100.236 260.254 123.036 318.027C140.069 361.206 112.148 391.748 84.0229 422.575C74.0561 433.503 64.0553 444.\
                431 56 456L183.007 337.677Z
                """)
        }
    }

    // The same picture as in CorePeek.
    private static let claude = """
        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
        """
}
