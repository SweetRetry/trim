import CoreGraphics

struct ExternalDisplay: Identifiable, Equatable {
    enum Control: Equatable { case hardware, gamma }

    let id: CGDirectDisplayID
    let name: String
    let control: Control
    var brightness: Double
    var volume: Double?
}

extension [ExternalDisplay] {
    func named(_ name: String) -> ExternalDisplay? {
        first { $0.name == name } ?? (count == 1 ? first : nil)
    }
}
