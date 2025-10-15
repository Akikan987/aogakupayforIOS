import Foundation
import FirebaseFirestore

public final class FirestoreService {
    public static let shared = FirestoreService()
    private init() {}

    public func getDocuments(_ query: Query) async throws -> [QueryDocumentSnapshot] {
        try await withCheckedThrowingContinuation { continuation in
            query.getDocuments { snapshot, error in
                if let error = error {
                    continuation.resume(throwing: error)
                    return
                }
                continuation.resume(returning: snapshot?.documents ?? [])
            }
        }
    }

    public func getDocument(_ reference: DocumentReference) async throws -> DocumentSnapshot {
        try await withCheckedThrowingContinuation { continuation in
            reference.getDocument { snapshot, error in
                if let error = error {
                    continuation.resume(throwing: error)
                    return
                }
                if let snapshot = snapshot {
                    continuation.resume(returning: snapshot)
                } else {
                    continuation.resume(throwing: NSError(domain: "FirestoreService", code: -1, userInfo: [NSLocalizedDescriptionKey: "Document not found"]))
                }
            }
        }
    }
}
