import Foundation

public enum AppEndpoints {
    /// Toggle or environment override for development vs production.
    /// In DEBUG builds or when LOCAL_DEV is true, routes to local SaaS server.
    public static var isLocalDev: Bool {
        #if DEBUG
        return true
        #else
        // If local server is running or user environment variable is set
        if let env = ProcessInfo.processInfo.environment["DISKSWEEP_LOCAL_DEV"], env == "1" {
            return true
        }
        return true // Default to local for rapid testing
        #endif
    }

    public static var baseUrl: String {
        isLocalDev ? "http://localhost:4000" : "https://disksweep.app"
    }

    public static var pricingUrl: URL {
        URL(string: "\(baseUrl)/#pricing")!
    }

    public static func checkoutUrl(plan: String, machine: String) -> URL {
        let encodedMachine = machine.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        return URL(string: "\(baseUrl)/#pricing")!
    }

    public static func upgradeUrl(from: String, key: String) -> URL {
        let encodedKey = key.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        return URL(string: "\(baseUrl)/#pricing?from=\(from)&key=\(encodedKey)")!
    }

    public static func manageUrl(email: String, key: String) -> URL {
        let encodedEmail = email.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let encodedKey = key.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        return URL(string: "\(baseUrl)/admin/?email=\(encodedEmail)&key=\(encodedKey)")!
    }
}
