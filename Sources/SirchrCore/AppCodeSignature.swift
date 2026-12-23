import Foundation
#if canImport(Security)
import Security

public enum AppCodeSignature {
    /// Matches `codesign --verify --strict --deep`, plus every architecture slice.
    public static var strictFlags: SecCSFlags {
        SecCSFlags(
            rawValue: kSecCSCheckAllArchitectures
                | kSecCSStrictValidate
                | kSecCSCheckNestedCode
        )
    }

    public static func designatedRequirement(of app: URL) throws -> String {
        var staticCode: SecStaticCode?
        let createStatus = SecStaticCodeCreateWithPath(app as CFURL, SecCSFlags(), &staticCode)
        guard createStatus == errSecSuccess, let staticCode else {
            throw AppUpdateError.signatureMismatch
        }
        var requirement: SecRequirement?
        let reqStatus = SecCodeCopyDesignatedRequirement(staticCode, SecCSFlags(), &requirement)
        guard reqStatus == errSecSuccess, let requirement else {
            throw AppUpdateError.signatureMismatch
        }
        var text: CFString?
        let textStatus = SecRequirementCopyString(requirement, SecCSFlags(), &text)
        guard textStatus == errSecSuccess, let text else {
            throw AppUpdateError.signatureMismatch
        }
        return text as String
    }

    public static func app(_ app: URL, satisfiesDesignatedRequirement requirement: String) throws -> Bool {
        var staticCode: SecStaticCode?
        let createStatus = SecStaticCodeCreateWithPath(app as CFURL, SecCSFlags(), &staticCode)
        guard createStatus == errSecSuccess, let staticCode else {
            return false
        }
        var parsed: SecRequirement?
        let parseStatus = SecRequirementCreateWithString(requirement as CFString, SecCSFlags(), &parsed)
        guard parseStatus == errSecSuccess, let parsed else {
            throw AppUpdateError.signatureMismatch
        }
        let status = SecStaticCodeCheckValidity(staticCode, strictFlags, parsed)
        return status == errSecSuccess
    }
}
#endif
