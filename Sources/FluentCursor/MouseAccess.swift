import CoreGraphics

struct MouseAccess: Equatable {
    enum Step: String {
        case listen = "Observe mouse movement"
        case post = "Move the pointer"

        var explanation: String {
            switch self {
            case .listen: return "Fluent Cursor watches mouse movement and drags to detect display edges. It does not listen for global keystrokes."
            case .post: return "Fluent Cursor posts pointer movements to align the cursor when it crosses a display edge."
            }
        }
    }

    let listen: Bool
    let post: Bool
    var missing: Step? { !listen ? .listen : (!post ? .post : nil) }

    static func current() -> Self {
        Self(listen: CGPreflightListenEventAccess(), post: CGPreflightPostEventAccess())
    }

    // Never switch to another permission if access changed while the dialog was open.
    func request(_ step: Step, listenRequest: () -> Bool = CGRequestListenEventAccess,
                 postRequest: () -> Bool = CGRequestPostEventAccess) {
        guard missing == step else { return }
        switch step {
        case .listen: _ = listenRequest()
        case .post: _ = postRequest()
        }
    }
}
