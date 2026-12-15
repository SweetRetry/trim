import CoreGraphics

struct Display: Identifiable, Equatable {
    enum Control: Equatable { case builtIn, hardware, gamma }

    let id: CGDirectDisplayID
    let name: String
    let control: Control
    var brightness: Double
    var volume: Double?
}

extension [Display] {
    func named(_ name: String) -> Display? {
        let external = filter { $0.control != .builtIn }
        return external.first { $0.name == name } ?? (external.count == 1 ? external.first : nil)
    }
}
