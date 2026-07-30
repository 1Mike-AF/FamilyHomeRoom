import Foundation
import SwiftData

/// A student. NOT year-scoped — persists across school years; per-year facts
/// (grade level) live on `Enrollment`.
@Model
final class Student {
    var id: UUID = UUID()
    var firstName: String = ""
    var lastName: String = ""
    var preferredName: String = ""              // "" = use firstName
    var birthDate: Date = Date.distantPast      // Date.distantPast = unset; drives ages-6–17 compulsory banner
    var colorHex: String = "#4F8EF7"
    var avatarFilename: String = ""             // bytes live outside SwiftData (iCloud Documents/Avatars/)
    var isActive: Bool = true
    var sortOrder: Double = 0
    var notes: String = ""
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now

    init(firstName: String = "", lastName: String = "", birthDate: Date = Date.distantPast,
         colorHex: String = "#4F8EF7", sortOrder: Double = 0) {
        self.firstName = firstName
        self.lastName = lastName
        self.birthDate = birthDate
        self.colorHex = colorHex
        self.sortOrder = sortOrder
    }

    var displayName: String {
        preferredName.isEmpty ? firstName : preferredName
    }

    var fullName: String {
        [firstName, lastName].filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// Age in whole years, nil if birthDate unset.
    var age: Int? {
        guard birthDate != Date.distantPast else { return nil }
        return Calendar.current.dateComponents([.year], from: birthDate, to: .now).year
    }

    /// Illinois compulsory attendance is ages 6–17 (105 ILCS 5/26-1).
    var isCompulsoryAge: Bool {
        guard let age else { return false }
        return (6...17).contains(age)
    }
}
