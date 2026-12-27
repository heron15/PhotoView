// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Problems the user can read and act on.
public enum PhotoError: LocalizedError, Equatable {
    case unreadable(String)
    case cannotWrite(String)
    case nameTaken(String)
    case invalidName
    case noSubject
    case noText

    public var errorDescription: String? {
        switch self {
        case .unreadable(let name): "“\(name)” cannot be opened. The file may be damaged or missing, or PhotoView may not be allowed to read its folder."
        case .cannotWrite(let name): "“\(name)” could not be saved. Check that you can write to this folder and that the disk is not full."
        case .nameTaken(let name): "“\(name)” already exists in this folder. Choose another name."
        case .invalidName: "A name cannot be empty, start with a dot, or contain “/” or “:”."
        case .noSubject: "No clear subject was found in this photo."
        case .noText: "No text was found in this photo."
        }
    }
}
