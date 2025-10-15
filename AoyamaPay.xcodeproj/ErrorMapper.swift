import Foundation
import FirebaseAuth
import FirebaseFunctions

/// 共通のエラーメッセージ変換ユーティリティ
/// - Firebase Auth / Functions / ネットワーク系のNSErrorをユーザー向け文言に整形
public enum ErrorMapper {
    public static func userMessage(from error: Error) -> String {
        let ns = error as NSError

        // Firebase Functions のエラー
        if ns.domain == FunctionsErrorDomain {
            let code = FunctionsErrorCode(rawValue: ns.code)
            switch code {
            case .unauthenticated:
                return "認証が必要です。再度ログインしてください。"
            case .invalidArgument:
                return ns.localizedDescription
            case .failedPrecondition:
                return ns.localizedDescription
            case .notFound:
                return "対象が見つかりません。入力内容をご確認ください。"
            case .alreadyExists:
                return ns.localizedDescription
            default:
                return "処理に失敗しました。時間をおいて再度お試しください。"
            }
        }

        // Firebase Auth のエラー
        if ns.domain == AuthErrorDomain, let code = AuthErrorCode.Code(rawValue: ns.code) {
            switch code {
            case .invalidEmail:
                return "メールアドレスの形式が正しくありません。"
            case .emailAlreadyInUse:
                return "このメールアドレスは既に使用されています。"
            case .weakPassword:
                return "パスワードは6文字以上で入力してください。"
            case .wrongPassword, .userNotFound:
                return "サインインできません。メールアドレスとパスワードをご確認ください。"
            case .networkError:
                return "ネットワークに接続できません。通信環境をご確認ください。"
            case .tooManyRequests:
                return "リクエストが多すぎます。しばらくしてからお試しください。"
            default:
                return ns.localizedDescription
            }
        }

        // ネットワーク系（一般）
        if ns.domain == NSURLErrorDomain {
            return "ネットワークに接続できません。通信環境をご確認ください。"
        }

        // デフォルト
        return ns.localizedDescription
    }
}
