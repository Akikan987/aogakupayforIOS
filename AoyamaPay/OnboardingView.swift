//
//  OnboardingView.swift
//  VWallet
//
//  Created by うーたん on 2025/03/13.
//

import SwiftUI
import FirebaseAuth
import FirebaseFirestore
import FirebaseFunctions
import WebKit
import Foundation
import UIKit

// グローバルenum AccountTypeを使うため、ここでのBankAccountType定義は削除

struct CountryCode: Decodable, Identifiable {
    let code: String
    let name: String
    var id: String { code }
}

extension CountryCode {
    static let all: [CountryCode] = {
        guard let url = Bundle.main.url(forResource: "CountryCodes", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let codes = try? JSONDecoder().decode([CountryCode].self, from: data) else {
            return []
        }
        return codes
    }()

    static func loadAll() -> [CountryCode] {
        return CountryCode.all
    }
}

// FacultyDepartment構造体およびextensionはFacultyDepartments.json 由来
struct FacultyDepartment: Decodable, Identifiable {
    let faculty: String
    let departments: [String]
    var id: String { faculty }
}

extension FacultyDepartment {
    // FacultyDepartments.json 由来の学部・学科リストを取得
    static let all: [FacultyDepartment] = {
        guard let url = Bundle.main.url(forResource: "FacultyDepartments", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([FacultyDepartment].self, from: data) else {
            return []
        }
        return list
    }()

    static func loadAll() -> [FacultyDepartment] {
        return FacultyDepartment.all
    }
}

extension OnboardingView {
    struct ConsumerForm {
        var email = ""
        var password = ""
        var passwordConfirm = ""
        var lastNameKanji = ""
        var firstNameKanji = ""
        var lastNameKana = ""
        var firstNameKana = ""
        var birthYear = Strings.birthYearPlaceholder
        var birthMonth = Strings.birthMonthPlaceholder
        var birthDay = Strings.birthDayPlaceholder
        var studentID = ""
        var nicknameNew = ""
        var phoneNumber = ""
        var faculty = ""
        var department = ""
        var facultyTouched = false
        var departmentTouched = false  // 追加: 学科未選択エラー制御用
        var countryCodeIndex = 0
        var userID = ""
    }
    struct MerchantForm {
        var email = ""
        var password = ""
        var passwordConfirm = ""
        var storeName = ""
        var phoneNumber = ""
        var bankName = ""                         // 追加: 金融機関名
        var branchName = ""
        // AccountTypeはグローバルenum AccountTypeを使用
        // 変更: bankAccountTypeを文字列として扱う
        var bankAccountType = "普通"              // 変更: デフォルトを「普通」に設定
        var accountNumber = ""
        var accountHolder = ""
        var representativeLastNameKanji = ""
        var representativeFirstNameKanji = ""
        var representativeLastNameKana = ""
        var representativeFirstNameKana = ""
        var representativeStudentID = ""
        var countryCodeIndex = 0
        var userID = ""
        var wantsBankTransfer: Bool = false
    }
}

struct OnboardingView: View {
    enum UserType {
        case consumer
        case merchant
    }
    enum Destination: Hashable {
        case profileSetup
        case signIn
    }

    @State private var navigationPath = NavigationPath()
    @State private var userType: UserType = .consumer
    @State private var consumerForm = ConsumerForm()
    @State private var merchantForm = MerchantForm()
    @State private var countryCodes: [CountryCode] = []
    @State private var facultyDepartments: [FacultyDepartment] = []
    @State private var fieldErrors: [String] = []

    @State private var showPassword: Bool = false
    @State private var showPasswordConfirm: Bool = false
    @State private var agreeTerms: Bool = false
    
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    // Firebase registration & verification states
    @State private var isRegistering: Bool = false
    @State private var registrationError: String? = nil
    @State private var isEmailVerificationSent: Bool = false
    @State private var isEmailVerified: Bool = false
    @State private var resendVerificationMessage: String? = nil

    // Sign In Sheet states replaced by navigation
    @State private var signInEmail: String = ""
    @State private var signInPassword: String = ""
    @State private var signInError: String? = nil
    @State private var isSigningIn: Bool = false
    @State private var showSignInPassword: Bool = false
    @State private var showPasswordResetSheet = false

    // Terms sheet
    @State private var showTermsSheet: Bool = false

    // 新しい口座種別リスト
    private let accountTypeList = ["普通", "当座", "貯蓄"]

    var departmentsForSelectedFaculty: [String] {
        // facultyDepartmentsはFacultyDepartments.json 由来のリストであり、選択学部に対応する学科を返す
        facultyDepartments.first(where: { $0.faculty == consumerForm.faculty })?.departments ?? []
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            ZStack {
                Color(.systemGroupedBackground).ignoresSafeArea()

                VStack(spacing: 20) {
                    Spacer(minLength: 40)

                    Image(uiImage: UIImage(named: "onboarding_image") ?? UIImage())
                        .resizable()
                        .scaledToFit()
                        .frame(height: 280)
                        .accessibilityLabel("Onboarding illustration")
                        .padding(.top, 12)

                    VStack(spacing: 16) {
                        Text("ようこそ！")
                            .font(.system(size: 38, weight: .semibold))
                            .foregroundColor(Color.primary)
                            .multilineTextAlignment(.center)

                        Text("青学ペイで青山祭をもっと便利で賢く！")
                            .font(.system(size: 17))
                            .foregroundColor(Color.secondary)
                            .multilineTextAlignment(.center)
                            .lineSpacing(6)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 24)
                    }
                    .padding(.horizontal, 24)

                    VStack(spacing: 22) {
                        Button(action: {
                            withAnimation {
                                navigationPath.append(Destination.profileSetup)
                            }
                        }) {
                            Text("新規登録")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundColor(Color.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 54)
                        }
                        .background(Color.accentColor)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .shadow(color: Color.black.opacity(0.15), radius: 8, x: 0, y: 4)
                        .padding(.horizontal, 32)

                        Button(action: {
                            navigationPath.append(Destination.signIn)
                        }) {
                            Text("サインイン")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundColor(Color.accentColor)
                                .frame(maxWidth: .infinity)
                                .frame(height: 52)
                        }
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .shadow(color: Color.black.opacity(0.15), radius: 8, x: 0, y: 4)
                        .overlay(
                            RoundedRectangle(cornerRadius: 16).stroke(Color.gray.opacity(0.35), lineWidth: 1.5)
                        )
                        .padding(.horizontal, 32)
                    }
                    .padding(.bottom, 10)

                    Spacer(minLength: 32)
                }
            }
            .navigationDestination(for: Destination.self) { destination in
                switch destination {
                case .profileSetup:
                    profileSetupView
                        .navigationTitle("新規登録")
                        .navigationBarTitleDisplayMode(.inline)
                case .signIn:
                    signInView
                        .navigationTitle("サインイン")
                        .navigationBarTitleDisplayMode(.inline)
                }
            }
            .sheet(isPresented: $showTermsSheet) {
                NavigationView {
                    WebView(htmlFileName: "terms")
                        .navigationBarTitle("利用規約", displayMode: .inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("閉じる") {
                                    showTermsSheet = false
                                }
                            }
                        }
                }
            }
            .onAppear {
                if countryCodes.isEmpty {
                    countryCodes = CountryCode.all
                }
                // facultyDepartmentsはFacultyDepartments.json からロード
                if facultyDepartments.isEmpty {
                    facultyDepartments = FacultyDepartment.all // FacultyDepartments.json からロード
                }
            }
        }
    }

    private var profileSetupView: some View {
        let colorScheme = self.colorScheme
        return ZStack {
            Color(.systemGroupedBackground).ignoresSafeArea()
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 32) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("青学ペイ アカウントを作成")
                            .font(.largeTitle)
                            .fontWeight(.bold)
                            .foregroundColor(Color.primary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 24)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        Text("青学ペイは青山学院大学の関係者だけがご利用いただけます。")
                            .font(.body)
                            .foregroundColor(Color.secondary)
                            .lineSpacing(5)
                            .padding(.horizontal, 24)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.top, 24)

                    Picker(selection: $userType, label: Text("")) {
                        Text("学生・教職員").tag(UserType.consumer)
                        Text("クラブ・サークル").tag(UserType.merchant)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 24)

                    if isEmailVerificationSent && !isEmailVerified {
                        VStack(spacing: 16) {
                            Text("認証メールを送信しました。メールのリンクを踏んで認証を完了してください。")
                                .font(.body)
                                .foregroundColor(Color.accentColor)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 24)

                            Text("メールが届かない場合は迷惑メールフォルダもご確認ください。")
                                .font(.caption)
                                .foregroundColor(Color.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 24)

                            Button(action: {
                                resendVerificationMessage = nil
                                if Task.isCancelled { return }
                                resendEmailVerification()
                            }) {
                                Text("認証メールを再送")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 44)
                                    .background(Color.accentColor)
                                    .cornerRadius(14)
                            }
                            .padding(.horizontal, 24)
                            .disabled(isRegistering)
                            .opacity(isRegistering ? 0.5 : 1.0)

                            if let resendVerificationMessage = resendVerificationMessage {
                                Text(resendVerificationMessage)
                                    .font(.footnote)
                                    .foregroundColor(resendVerificationMessage.contains("成功") ? Color.green : Color.red)
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 24)
                            }

                            Button(action: {
                                if Task.isCancelled { return }
                                checkEmailVerification()
                            }) {
                                Text("認証メールを確認")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 44)
                                    .background(Color.accentColor)
                                    .cornerRadius(14)
                            }
                            .padding(.horizontal, 24)
                            .disabled(isRegistering)
                            .opacity(isRegistering ? 0.5 : 1.0)

                            if let registrationError = registrationError {
                                Text(registrationError)
                                    .font(.footnote)
                                    .foregroundColor(.red)
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 24)
                            }

                            Spacer(minLength: 48)
                        }
                    } else {
                        Group {
                            if userType == .consumer {
                                FieldRow(
                                    title: "メールアドレス",
                                    placeholder: Strings.placeholderEmail,
                                    text: $consumerForm.email,
                                    error: emailError,
                                    hint: "ログインに使用します",
                                    onCommit: { validateEmail() },
                                    keyboardType: .emailAddress,
                                    textContentType: .emailAddress,
                                    autocapitalization: .none
                                )
                                .environment(\.colorScheme, colorScheme)
                                .padding(.horizontal, 24)
                                .padding(.bottom, 6)

                                FieldRow(
                                    title: "ユーザーID",
                                    placeholder: "任意のIDを入力",
                                    text: $consumerForm.userID,
                                    error: userIDError,
                                    hint: "半角英数字・6〜20文字以内、予約語は不可",
                                    onCommit: { validateUserID() },
                                    keyboardType: .asciiCapable,
                                    autocapitalization: .none
                                )
                                .environment(\.colorScheme, colorScheme)
                                .padding(.horizontal, 24)
                                .padding(.bottom, 6)

                                // 【追加】ユーザーIDとパスワードの間に区分線を追加（merchantと同様）
                                Divider()
                                    .frame(height: 1.8)
                                    .background(colorScheme == .dark ? Color.white.opacity(0.10) : Color.gray.opacity(0.25))
                                    .padding(.vertical, 6)
                                    .padding(.horizontal, 24)

                                // 追加: consumerのパスワード入力欄復活 (merchantと同様)
                                FieldRow(
                                    title: "パスワード",
                                    placeholder: "パスワードを入力",
                                    text: $consumerForm.password,
                                    error: passwordError,
                                    hint: Strings.hintPassword,
                                    onCommit: { validatePassword() },
                                    keyboardType: .default,
                                    textContentType: .password,
                                    autocapitalization: .none,
                                    isSecure: !showPassword,
                                    toggleSecure: { showPassword.toggle() }
                                )
                                .environment(\.colorScheme, colorScheme)
                                .padding(.horizontal, 24)
                                .padding(.bottom, 6)

                                FieldRow(
                                    title: "パスワード確認",
                                    placeholder: "パスワードを再入力",
                                    text: $consumerForm.passwordConfirm,
                                    error: passwordConfirmError,
                                    onCommit: { validatePasswordConfirm() },
                                    keyboardType: .default,
                                    textContentType: .password,
                                    autocapitalization: .none,
                                    isSecure: !showPasswordConfirm,
                                    toggleSecure: { showPasswordConfirm.toggle() }
                                )
                                .environment(\.colorScheme, colorScheme)
                                .padding(.horizontal, 24)
                                .padding(.bottom, 6)

                                Divider()
                                    .frame(height: 1.8)
                                    .background(colorScheme == .dark ? Color.white.opacity(0.10) : Color.gray.opacity(0.25))
                                    .padding(.vertical, 6)
                                    .padding(.horizontal, 24)

                                VStack(alignment: .leading, spacing: 12) { // Changed spacing from 0 to 12 to match FieldRow spacing
                                    VStack(alignment: .leading, spacing: 12) { // Added spacing for text and description to align with FieldRows
                                        Text("氏名（漢字）")
                                            .font(.callout)
                                            .fontWeight(.bold)
                                            .foregroundColor(.secondary)
                                            .textCase(.uppercase)
                                        
                                        Text("学生証に記載されている通りに正確に入力してください。")
                                            .font(.caption2)
                                            .foregroundColor(.gray)
                                    }
                                    .padding(.horizontal, 24)

                                    FieldRowPair(
                                        title: "",
                                        firstTitle: "姓",
                                        firstText: $consumerForm.lastNameKanji,
                                        firstError: lastNameKanjiError,
                                        firstOnCommit: { validateLastNameKanji() },
                                        secondTitle: "名",
                                        secondText: $consumerForm.firstNameKanji,
                                        secondError: firstNameKanjiError,
                                        secondOnCommit: { validateFirstNameKanji() }
                                    )
                                    .environment(\.colorScheme, colorScheme)
                                    .padding(.horizontal, 24)
                                }
                                .padding(.bottom, 6)

                                FieldRowPair(
                                    title: "氏名（カナ）",
                                    firstTitle: "セイ",
                                    firstText: $consumerForm.lastNameKana,
                                    firstError: lastNameKanaError,
                                    firstOnCommit: { validateLastNameKana() },
                                    secondTitle: "メイ",
                                    secondText: $consumerForm.firstNameKana,
                                    secondError: firstNameKanaError,
                                    secondOnCommit: { validateFirstNameKana() }
                                )
                                .environment(\.colorScheme, colorScheme)
                                .padding(.horizontal, 24)
                                .padding(.bottom, 6)

                                Divider()
                                    .frame(height: 1.8)
                                    .background(colorScheme == .dark ? Color.white.opacity(0.10) : Color.gray.opacity(0.25))
                                    .padding(.vertical, 6)
                                    .padding(.horizontal, 24)

                                VStack(alignment: .leading, spacing: 12) {
                                    Text("生年月日")
                                        .foregroundColor(.secondary)
                                        .font(.callout).bold()
                                        .textCase(.uppercase)

                                    HStack(spacing: 18) {
                                        Menu {
                                            ForEach(OnboardingView.yearRange, id: \.self) { value in
                                                Button {
                                                    consumerForm.birthYear = value
                                                    validateBirthDate()
                                                } label: {
                                                    Text(value)
                                                }
                                                .frame(height: 54)
                                                .padding(.vertical, 18)
                                                .padding(.horizontal, 16)
                                            }
                                            if OnboardingView.yearRange.isEmpty {
                                                Text("選択肢がありません")
                                            }
                                        } label: {
                                            HStack(spacing: 4) {
                                                Text(consumerForm.birthYear == Strings.birthYearPlaceholder ? Strings.birthYearPlaceholder : consumerForm.birthYear)
                                                    .foregroundColor(consumerForm.birthYear == Strings.birthYearPlaceholder ? .secondary : .primary)
                                                    .lineLimit(1)
                                                    .truncationMode(.tail)
                                                    .fixedSize(horizontal: true, vertical: false)
                                                Spacer()
                                                Image(systemName: "chevron.down")
                                                    .foregroundColor(.gray)
                                                    .font(.body)
                                            }
                                            .font(.body)
                                            .frame(height: 54)
                                            .padding(.horizontal, 16)
                                            .background(colorScheme == .light ? Color.white : Color(.secondarySystemBackground))
                                            .cornerRadius(16)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 16)
                                                    .stroke(birthDateError == nil ? (colorScheme == .dark ? Color.white.opacity(0.3) : Color.gray.opacity(0.35)) : Color.red, lineWidth: 1.5)
                                            )
                                        }

                                        Menu {
                                            ForEach(OnboardingView.monthRange, id: \.self) { value in
                                                Button {
                                                    consumerForm.birthMonth = value
                                                    validateBirthDate()
                                                } label: {
                                                    Text(value)
                                                }
                                                .frame(height: 54)
                                                .padding(.vertical, 18)
                                                .padding(.horizontal, 16)
                                            }
                                            if OnboardingView.monthRange.isEmpty {
                                                Text("選択肢がありません")
                                            }
                                        } label: {
                                            HStack(spacing: 4) {
                                                Text(consumerForm.birthMonth == Strings.birthMonthPlaceholder ? Strings.birthMonthPlaceholder : consumerForm.birthMonth)
                                                    .foregroundColor(consumerForm.birthMonth == Strings.birthMonthPlaceholder ? .secondary : .primary)
                                                    .lineLimit(1)
                                                    .truncationMode(.tail)
                                                    .fixedSize(horizontal: true, vertical: false)
                                                Spacer()
                                                Image(systemName: "chevron.down")
                                                    .foregroundColor(.gray)
                                                    .font(.body)
                                            }
                                            .font(.body)
                                            .frame(height: 54)
                                            .padding(.horizontal, 16)
                                            .background(colorScheme == .light ? Color.white : Color(.secondarySystemBackground))
                                            .cornerRadius(16)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 16)
                                                    .stroke(birthDateError == nil ? (colorScheme == .dark ? Color.white.opacity(0.3) : Color.gray.opacity(0.35)) : Color.red, lineWidth: 1.5)
                                            )
                                        }

                                        Menu {
                                            ForEach(OnboardingView.dayRange, id: \.self) { value in
                                                Button {
                                                    consumerForm.birthDay = value
                                                    validateBirthDate()
                                                } label: {
                                                    Text(value)
                                                }
                                                .frame(height: 54)
                                                .padding(.vertical, 18)
                                                .padding(.horizontal, 16)
                                            }
                                            if OnboardingView.dayRange.isEmpty {
                                                Text("選択肢がありません")
                                            }
                                        } label: {
                                            HStack(spacing: 4) {
                                                Text(consumerForm.birthDay == Strings.birthDayPlaceholder ? Strings.birthDayPlaceholder : consumerForm.birthDay)
                                                    .foregroundColor(consumerForm.birthDay == Strings.birthDayPlaceholder ? .secondary : .primary)
                                                    .lineLimit(1)
                                                    .truncationMode(.tail)
                                                    .fixedSize(horizontal: true, vertical: false)
                                                Spacer()
                                                Image(systemName: "chevron.down")
                                                    .foregroundColor(.gray)
                                                    .font(.body)
                                            }
                                            .font(.body)
                                            .frame(height: 54)
                                            .padding(.horizontal, 16)
                                            .background(colorScheme == .light ? Color.white : Color(.secondarySystemBackground))
                                            .cornerRadius(16)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 16)
                                                    .stroke(birthDateError == nil ? (colorScheme == .dark ? Color.white.opacity(0.3) : Color.gray.opacity(0.35)) : Color.red, lineWidth: 1.5)
                                            )
                                        }
                                    }

                                    if consumerForm.birthYear != Strings.birthYearPlaceholder && consumerForm.birthMonth != Strings.birthMonthPlaceholder && consumerForm.birthDay != Strings.birthDayPlaceholder, let birthDateError = birthDateError {
                                        Text(birthDateError)
                                            .font(.caption2)
                                            .foregroundColor(.red)
                                            .padding(.top, 2)
                                            .padding(.leading, 2)
                                    }
                                }
                                .padding(.horizontal, 24)
                                .padding(.bottom, 6)

                                FieldRow(
                                    title: "学生番号",
                                    placeholder: "12345678",
                                    text: $consumerForm.studentID,
                                    error: studentIDError,
                                    onCommit: { validateStudentID() },
                                    keyboardType: .numberPad,
                                    autocapitalization: .none
                                )
                                .environment(\.colorScheme, colorScheme)
                                .padding(.horizontal, 24)
                                .padding(.bottom, 6)

                                VStack(alignment: .leading, spacing: 12) {
                                    Text("学部")
                                        .foregroundColor(.secondary)
                                        .font(.callout).bold()
                                        .textCase(.uppercase)

                                    // FacultyDepartments.json の内容を元に選択肢を構築 - 学部メニュー
                                    Menu {
                                        if !facultyDepartments.isEmpty {
                                            ForEach(facultyDepartments) { fd in
                                                Button {
                                                    consumerForm.faculty = fd.faculty
                                                    consumerForm.department = ""
                                                    consumerForm.facultyTouched = true
                                                    consumerForm.departmentTouched = false  // 学部変更時は学科タッチリセット
                                                } label: {
                                                    Text(fd.faculty)
                                                }
                                            }
                                        } else {
                                            Text("選択肢がありません")
                                        }
                                    } label: {
                                        HStack {
                                            if consumerForm.faculty.isEmpty {
                                                Text("学部を選択")
                                                    .foregroundColor(.secondary)
                                            } else {
                                                Text(consumerForm.faculty)
                                                    .foregroundColor(.primary)
                                            }
                                            Spacer()
                                            Image(systemName: "chevron.down")
                                                .foregroundColor(.gray)
                                        }
                                        .font(.body)
                                        .frame(height: 54)
                                        .padding(.horizontal, 16)
                                        .background(colorScheme == .light ? Color.white : Color(.secondarySystemBackground))
                                        .cornerRadius(16)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 16)
                                                .stroke(
                                                    (consumerForm.facultyTouched && consumerForm.faculty.isEmpty) ? Color.red :
                                                    (colorScheme == .dark ? Color.white.opacity(0.3) : Color.gray.opacity(0.35)),
                                                    lineWidth: 1.5
                                                )
                                        )
                                    }
                                    if consumerForm.facultyTouched && consumerForm.faculty.isEmpty {
                                        Text("※ 学部を選択してください。")
                                            .font(.caption2)
                                            .foregroundColor(.red)
                                            .padding(.top, 2)
                                            .padding(.leading, 2)
                                    }
                                }
                                .padding(.horizontal, 24)
                                .padding(.bottom, 6)

                                // 修正箇所ここから
                                VStack(alignment: .leading, spacing: 12) {
                                    Text("学科")
                                        .foregroundColor(.secondary)
                                        .font(.callout).bold()
                                        .textCase(.uppercase)

                                    VStack(alignment: .leading, spacing: 0) {
                                        // FacultyDepartments.json の内容を元に選択肢を構築 - 学科メニュー
                                        Menu {
                                            if !departmentsForSelectedFaculty.isEmpty {
                                                ForEach(departmentsForSelectedFaculty, id: \.self) { dept in
                                                    Button {
                                                        consumerForm.department = dept
                                                    } label: {
                                                        Text(dept)
                                                    }
                                                }
                                            } else {
                                                Text("選択肢がありません")
                                            }
                                        } label: {
                                            HStack {
                                                if consumerForm.department.isEmpty {
                                                    Text("学科を選択")
                                                        .foregroundColor(.secondary)
                                                } else {
                                                    Text(consumerForm.department)
                                                        .foregroundColor(.primary)
                                                }
                                                Spacer()
                                                Image(systemName: "chevron.down")
                                                    .foregroundColor(.gray)
                                            }
                                            .font(.body)
                                            .frame(height: 54)
                                            .padding(.horizontal, 16)
                                            .background(colorScheme == .light ? Color.white : Color(.secondarySystemBackground))
                                            .cornerRadius(16)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 16)
                                                    .stroke(
                                                        (consumerForm.departmentTouched && consumerForm.department.isEmpty) ? Color.red :
                                                        (colorScheme == .dark ? Color.white.opacity(0.3) : Color.gray.opacity(0.35)),
                                                        lineWidth: 1.5
                                                    )
                                            )
                                        }
                                    }
                                    .onTapGesture {
                                        consumerForm.departmentTouched = true
                                    }

                                    if consumerForm.departmentTouched && consumerForm.department.isEmpty {
                                        Text("※ 学科を選択してください。")
                                            .font(.caption2)
                                            .foregroundColor(.red)
                                            .padding(.top, 2)
                                            .padding(.leading, 2)
                                    }
                                }
                                .padding(.horizontal, 24)
                                .padding(.bottom, 6)
                                // 修正箇所ここまで

                                FieldRow(
                                    title: "ニックネーム",
                                    placeholder: "ニックネームを入力",
                                    text: $consumerForm.nicknameNew,
                                    error: nicknameNewError,
                                    hint: "12文字以内",
                                    onCommit: { validateNicknameNew() },
                                    keyboardType: .default,
                                    autocapitalization: .none
                                )
                                .environment(\.colorScheme, colorScheme)
                                .padding(.horizontal, 24)
                                .padding(.bottom, 6)

                                VStack(alignment: .leading, spacing: 12) {
                                    Text("電話番号 (ハイフンなし)")
                                        .foregroundColor(.secondary)
                                        .font(.callout).bold()
                                        .textCase(.uppercase)

                                    HStack(spacing: 16) {
                                        Picker(selection: $consumerForm.countryCodeIndex, label: Text(countryCodes.indices.contains(consumerForm.countryCodeIndex) ? countryCodes[consumerForm.countryCodeIndex].name : "日本")) {
                                            if countryCodes.isEmpty {
                                                Text("選択肢がありません")
                                            } else {
                                                ForEach(countryCodes.indices, id: \.self) { idx in
                                                    let country = countryCodes[idx]
                                                    Text(country.name).tag(idx)
                                                }
                                            }
                                        }
                                        .pickerStyle(.menu)
                                        .frame(width: 90)
                                        .padding(.horizontal, 10)
                                        .frame(height: 54)
                                        .background(colorScheme == .light ? Color.white : Color(.secondarySystemBackground))
                                        .cornerRadius(16)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 16)
                                                .stroke(phoneError == nil ? (colorScheme == .dark ? Color.white.opacity(0.3) : Color.gray.opacity(0.35)) : Color.red, lineWidth: 1.5)
                                        )

                                        refinedTextField(
                                            placeholder: "09012345678",
                                            text: $consumerForm.phoneNumber,
                                            keyboardType: .numberPad,
                                            autocapitalization: .none,
                                            error: nil,
                                            colorScheme: colorScheme
                                        )
                                        .onChange(of: consumerForm.phoneNumber) { _, _ in
                                            validatePhoneNumber()
                                        }
                                    }
                                    .frame(height: 54)

                                    if let phoneError = phoneError {
                                        Text(phoneError)
                                            .font(.caption2)
                                            .foregroundColor(.red)
                                            .padding(.top, 2)
                                            .padding(.leading, 2)
                                    }
                                }
                                .padding(.horizontal, 24)

                            } else if userType == .merchant {
                                FieldRow(
                                    title: "メールアドレス",
                                    placeholder: Strings.placeholderEmail,
                                    text: $merchantForm.email,
                                    error: emailError,
                                    hint: "ログインに使用します",
                                    onCommit: { validateEmail() },
                                    keyboardType: .emailAddress,
                                    textContentType: .emailAddress,
                                    autocapitalization: .none
                                )
                                .environment(\.colorScheme, colorScheme)
                                .padding(.horizontal, 24)
                                .padding(.bottom, 6)

                                FieldRow(
                                    title: "ユーザーID",
                                    placeholder: "任意のIDを入力",
                                    text: $merchantForm.userID,
                                    error: userIDError,
                                    hint: "半角英数字・6〜20文字以内、予約語は不可",
                                    onCommit: { validateUserID() },
                                    keyboardType: .asciiCapable,
                                    autocapitalization: .none
                                )
                                .environment(\.colorScheme, colorScheme)
                                .padding(.horizontal, 24)
                                .padding(.bottom, 6)

                                Divider()
                                    .frame(height: 1.8)
                                    .background(colorScheme == .dark ? Color.white.opacity(0.10) : Color.gray.opacity(0.25))
                                    .padding(.vertical, 6)
                                    .padding(.horizontal, 24)

                                FieldRow(
                                    title: "パスワード",
                                    placeholder: "パスワードを入力",
                                    text: $merchantForm.password,
                                    error: passwordError,
                                    hint: Strings.hintPassword,
                                    onCommit: { validatePassword() },
                                    keyboardType: .default,
                                    textContentType: .password,
                                    autocapitalization: .none,
                                    isSecure: !showPassword,
                                    toggleSecure: { showPassword.toggle() }
                                )
                                .environment(\.colorScheme, colorScheme)
                                .padding(.horizontal, 24)
                                .padding(.bottom, 6)

                                FieldRow(
                                    title: "パスワード確認",
                                    placeholder: "パスワードを再入力",
                                    text: $merchantForm.passwordConfirm,
                                    error: passwordConfirmError,
                                    onCommit: { validatePasswordConfirm() },
                                    keyboardType: .default,
                                    textContentType: .password,
                                    autocapitalization: .none,
                                    isSecure: !showPasswordConfirm,
                                    toggleSecure: { showPasswordConfirm.toggle() }
                                )
                                .environment(\.colorScheme, colorScheme)
                                .padding(.horizontal, 24)
                                .padding(.bottom, 6)

                                Divider()
                                    .frame(height: 1.8)
                                    .background(colorScheme == .dark ? Color.white.opacity(0.10) : Color.gray.opacity(0.25))
                                    .padding(.vertical, 6)
                                    .padding(.horizontal, 24)

                                FieldRow(
                                    title: "クラブ・サークル名",
                                    placeholder: "クラブ・サークル名を入力",
                                    text: $merchantForm.storeName,
                                    error: storeNameError,
                                    onCommit: { validateStoreName() },
                                    keyboardType: .default,
                                    autocapitalization: .none
                                )
                                .environment(\.colorScheme, colorScheme)
                                .padding(.horizontal, 24)
                                .padding(.bottom, 6)

                                VStack(alignment: .leading, spacing: 12) {
                                    Toggle(isOn: $merchantForm.wantsBankTransfer) {
                                        Text("売上金の口座振り込みを希望しますか？")
                                            .font(.body)
                                            .foregroundColor(.primary)
                                    }
                                    //.toggleStyle(.checkbox) // Removed as per instruction if present
                                    .padding(.horizontal, 24)
                                }
                                .padding(.bottom, 6)

                                if merchantForm.wantsBankTransfer {
                                    VStack(alignment: .leading, spacing: 12) {
                                        Text("口座情報")
                                            .font(.headline)
                                            .frame(maxWidth: .infinity, alignment: .leading) // 左寄せ
                                            .padding(.horizontal, 24)

                                        Text("売上精算金を振込で受け取り希望の場合は、入力してください。")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                            .frame(maxWidth: .infinity, alignment: .leading) // 左寄せ
                                            .padding(.horizontal, 24)
                                    }

                                    // 【追加】金融機関名入力欄を口座情報の一番上に追加
                                    FieldRow(
                                        title: "金融機関名",
                                        placeholder: "金融機関名を入力",
                                        text: $merchantForm.bankName,
                                        error: bankNameError,
                                        onCommit: { validateBankName() },
                                        keyboardType: .default,
                                        autocapitalization: .none
                                    )
                                    .environment(\.colorScheme, colorScheme)
                                    .padding(.horizontal, 24)
                                    .padding(.bottom, 6)

                                    Text("口座番号")
                                        .foregroundColor(.secondary)
                                        .font(.callout).bold()
                                        .textCase(.uppercase)
                                        .padding(.leading, 4)
                                        .padding(.bottom, 6)

                                    HStack(spacing: 16) {
                                        Picker("口座種別", selection: $merchantForm.bankAccountType) {
                                            // AccountType enumを使わずに固定文字列リストで実装
                                            ForEach(accountTypeList, id: \.self) { type in
                                                Text(type).tag(type)
                                            }
                                        }
                                        .pickerStyle(.menu)
                                        .frame(width: 90)
                                        .padding(.horizontal, 10)
                                        .frame(height: 54)
                                        .background(colorScheme == .light ? Color.white : Color(.secondarySystemBackground))
                                        .cornerRadius(16)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 16)
                                                .stroke(accountTypeError == nil ? (colorScheme == .dark ? Color.white.opacity(0.3) : Color.gray.opacity(0.35)) : Color.red, lineWidth: 1.5)
                                        )
                                        .onChange(of: merchantForm.bankAccountType) { _, _ in
                                            validateAccountType()
                                        }

                                        refinedTextField(
                                            placeholder: "口座番号を入力",
                                            text: $merchantForm.accountNumber,
                                            keyboardType: .numberPad,
                                            autocapitalization: .none,
                                            error: accountNumberError,
                                            colorScheme: colorScheme
                                        )
                                        .frame(height: 54)
                                        .frame(maxWidth: .infinity) // 追加: 電話番号入力と同じ幅にするため
                                    }
                                    .frame(minWidth: 0, maxWidth: .infinity) // 追加: HStack幅を広げる
                                    .padding(.horizontal, 24)

                                    if let accountTypeError = accountTypeError {
                                        Text(accountTypeError)
                                            .font(.caption2)
                                            .foregroundColor(.red)
                                            .padding(.top, 2)
                                            .padding(.leading, 28)
                                    }
                                    if let accountNumberError = accountNumberError {
                                        Text(accountNumberError)
                                            .font(.caption2)
                                            .foregroundColor(.red)
                                            .padding(.top, 2)
                                            .padding(.leading, 28)
                                    }

                                    FieldRow(
                                        title: "口座名義人",
                                        placeholder: "口座名義人を入力",
                                        text: $merchantForm.accountHolder,
                                        error: accountHolderError,
                                        onCommit: { validateAccountHolder() },
                                        keyboardType: .default,
                                        autocapitalization: .none
                                    )
                                    .environment(\.colorScheme, colorScheme)
                                    .padding(.horizontal, 24)
                                    .padding(.bottom, 6)

                                    Divider()
                                        .frame(height: 1.8)
                                        .background(colorScheme == .dark ? Color.white.opacity(0.10) : Color.gray.opacity(0.25))
                                        .padding(.vertical, 6)
                                        .padding(.horizontal, 24)

                                    FieldRowPair(
                                        title: "代表者氏名（漢字）",
                                        firstTitle: "姓",
                                        firstText: $merchantForm.representativeLastNameKanji,
                                        firstError: representativeLastNameKanjiError,
                                        firstOnCommit: { validateRepresentativeLastNameKanji() },
                                        secondTitle: "名",
                                        secondText: $merchantForm.representativeFirstNameKanji,
                                        secondError: representativeFirstNameKanjiError,
                                        secondOnCommit: { validateRepresentativeFirstNameKanji() }
                                    )
                                    .environment(\.colorScheme, colorScheme)
                                    .padding(.horizontal, 24)
                                    .padding(.bottom, 6)

                                    FieldRowPair(
                                        title: "代表者氏名（カナ）",
                                        firstTitle: "セイ",
                                        firstText: $merchantForm.representativeLastNameKana,
                                        firstError: representativeLastNameKanaError,
                                        firstOnCommit: { validateRepresentativeLastNameKana() },
                                        secondTitle: "メイ",
                                        secondText: $merchantForm.representativeFirstNameKana,
                                        secondError: representativeFirstNameKanaError,
                                        secondOnCommit: { validateRepresentativeFirstNameKana() }
                                    )
                                    .environment(\.colorScheme, colorScheme)
                                    .padding(.horizontal, 24)
                                    .padding(.bottom, 6)

                                    FieldRow(
                                        title: "学生番号（代表者）",
                                        placeholder: "12345678",
                                        text: $merchantForm.representativeStudentID,
                                        error: representativeStudentIDError,
                                        onCommit: { validateRepresentativeStudentID() },
                                        keyboardType: .numberPad,
                                        autocapitalization: .none
                                    )
                                    .environment(\.colorScheme, colorScheme)
                                    .padding(.horizontal, 24)
                                }

                            }

                            Divider()
                                .frame(height: 1.8)
                                .background(colorScheme == .dark ? Color.white.opacity(0.10) : Color.gray.opacity(0.25))
                                .padding(.vertical, 6)
                                .padding(.horizontal, 24)

                            VStack(spacing: 6) {
                                HStack(alignment: .center, spacing: 12) {
                                    Checkbox(isChecked: $agreeTerms, label: "利用規約に同意します。")
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("利用規約に同意します。")
                                            .font(.footnote)
                                            .foregroundColor(.primary)

                                        Text("利用規約とプライバシーポリシーをよく読み、同意の上で次に進んでください。")
                                            .font(.caption2)
                                            .foregroundColor(.secondary)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }

                                    Spacer()
                                }
                                HStack {
                                    Spacer()
                                    Button(action: {
                                        showTermsSheet = true
                                    }) {
                                        Text("利用規約の詳細を見る")
                                            .font(.footnote)
                                            .foregroundColor(Color.accentColor)
                                            .underline()
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 24)

                            if let registrationError = registrationError {
                                Text(registrationError)
                                    .font(.footnote)
                                    .foregroundColor(.red)
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 24)
                                    .padding(.top, 4)
                            }

                            Spacer(minLength: 4)

                            // 明示的な全必須項目チェックをletにまとめる
                            let consumerAllFieldsValid = lastNameKanjiError == nil &&
                                firstNameKanjiError == nil &&
                                lastNameKanaError == nil &&
                                firstNameKanaError == nil &&
                                birthDateError == nil &&
                                studentIDError == nil &&
                                nicknameNewError == nil &&
                                phoneError == nil &&
                                !consumerForm.faculty.isEmpty &&
                                !consumerForm.department.isEmpty

                            let merchantAllFieldsValid = storeNameError == nil &&
                                representativeLastNameKanjiError == nil &&
                                representativeFirstNameKanjiError == nil &&
                                representativeLastNameKanaError == nil &&
                                representativeFirstNameKanaError == nil &&
                                representativeStudentIDError == nil &&
                                phoneError == nil

                            Button(action: {
                                registrationError = nil
                                resendVerificationMessage = nil
                                if userType == .consumer {
                                    consumerForm.facultyTouched = true
                                    consumerForm.departmentTouched = true
                                }
                                validateAllInputs()
                                if (userType == .consumer ? consumerAllFieldsValid : merchantAllFieldsValid) {
                                    Task {
                                        if Task.isCancelled { return }
                                        await registerUserAndSendVerification()
                                    }
                                }
                            }) {
                                Group {
                                    if isRegistering {
                                        ProgressView()
                                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                    } else {
                                        Text("登録")
                                            .fontWeight(.semibold)
                                    }
                                }
                                .font(.headline)
                                .foregroundColor(Color.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 54)
                                .background(Color.accentColor)
                                .clipShape(RoundedRectangle(cornerRadius: 16))
                                .shadow(color: Color.black.opacity(0.15), radius: 8, x: 0, y: 4)
                                // Changed horizontal padding from 32 to 24 for alignment consistency with input fields
                                .padding(.horizontal, 24)
                            }
                            // 修正: disabledとallowsHitTestingは削除し常にタップ可能に
                        }
                    }
                }
            }
        }
    }

    private var signInView: some View {
        let colorScheme = self.colorScheme
        return VStack(spacing: 16) {
            Text("サインイン")
                .font(.largeTitle)
                .fontWeight(.bold)
                .foregroundColor(Color.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 32)
                .padding(.horizontal, 24)
                .padding(.bottom, 12)

            VStack(alignment: .leading, spacing: 12) {
                Text("メールアドレス")
                    .font(.callout)
                    .fontWeight(.bold)
                    .foregroundColor(.secondary)
                    .textCase(.uppercase)

                refinedTextField(
                    placeholder: Strings.placeholderEmail,
                    text: $signInEmail,
                    keyboardType: .emailAddress,
                    textContentType: .emailAddress,
                    autocapitalization: .none,
                    error: nil,
                    colorScheme: colorScheme
                )
                .padding(.bottom, 2)
            }
            .padding(.horizontal, 24)

            VStack(alignment: .leading, spacing: 12) {
                Text("パスワード")
                    .font(.callout)
                    .fontWeight(.bold)
                    .foregroundColor(.secondary)
                    .textCase(.uppercase)

                if showSignInPassword {
                    refinedTextField(
                        placeholder: "パスワードを入力",
                        text: $signInPassword,
                        keyboardType: .default,
                        textContentType: .password,
                        autocapitalization: .none,
                        error: nil,
                        suffix: {
                            AnyView(
                                Button(action: { showSignInPassword.toggle() }) {
                                    Image(systemName: "eye.slash.fill")
                                        .foregroundColor(Color.secondary)
                                        .font(.title3)
                                        .contentShape(Rectangle())
                                }
                                .accessibilityLabel("パスワードを非表示")
                            )
                        },
                        colorScheme: colorScheme
                    )
                } else {
                    refinedSecureField(
                        placeholder: "パスワードを入力",
                        text: $signInPassword,
                        textContentType: .password,
                        error: nil,
                        suffix: {
                            AnyView(
                                Button(action: { showSignInPassword.toggle() }) {
                                    Image(systemName: "eye.fill")
                                        .foregroundColor(Color.secondary)
                                        .font(.title3)
                                        .contentShape(Rectangle())
                                }
                                .accessibilityLabel("パスワードを表示")
                            )
                        },
                        colorScheme: colorScheme
                    )
                }
            }
            .padding(.horizontal, 24)

            // エラーを入力フィールド下ではなくボタン直上に1つだけ表示し、エラーがない時も高さ揃える
            if let signInError = signInError, !signInError.isEmpty {
                Text(signInError)
                    .font(.caption2)
                    .foregroundColor(.red)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 6)
                    .frame(maxWidth: .infinity, alignment: .center)
            } else {
                Spacer().frame(height: 21) // エラー未表示時も高さを維持
            }

            Spacer().frame(height: 20) // Added spacer to move sign-in button down

            Button(action: {
                signInError = nil
                Task {
                    if Task.isCancelled { return }
                    await signInUser()
                }
            }) {
                Group {
                    if isSigningIn {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                    } else {
                        Text("サインイン")
                            .fontWeight(.semibold)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(signInEmail.isEmpty || signInPassword.isEmpty || isSigningIn ? Color.gray.opacity(0.5) : Color.accentColor)
                .foregroundColor(.white)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .shadow(color: Color.black.opacity(0.15), radius: 8, x: 0, y: 4)
                .padding(.horizontal, 24)
            }
            .disabled(isSigningIn || signInEmail.isEmpty || signInPassword.isEmpty)

            Button(action: {
                showPasswordResetSheet = true
            }) {
                Text("パスワードを忘れた場合")
                    .font(.footnote)
                    .foregroundColor(Color.accentColor)
                    .underline()
                    .padding(.top, 4)
            }
            .accessibilityLabel("パスワードをリセットする")
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity, alignment: .trailing)

            Spacer()
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .sheet(isPresented: $showPasswordResetSheet) {
            PasswordResetSheetView(showSheet: $showPasswordResetSheet)
        }
    }

    /// All registration logic is now strictly Cloud Function-driven to match backend specification.
    /// The client creates the user in Firebase Auth, then immediately calls the 'registerUser' Cloud Function
    /// with a profile payload that matches backend validation and requirements.
    /// No direct Firestore writes are done here.
    private func registerUserAndSendVerification() async {
        guard !isRegistering else { return }
        validateAllInputs()
        guard emailError == nil,
              passwordError == nil,
              passwordConfirmError == nil,
              userIDError == nil,
              agreeTerms else {
            registrationError = "入力内容に誤りがあります。すべての項目を正しく入力し、利用規約に同意してください。"
            return
        }
        if userType == .consumer {
            guard lastNameKanjiError == nil,
                  firstNameKanjiError == nil,
                  lastNameKanaError == nil,
                  firstNameKanaError == nil,
                  birthDateError == nil,
                  studentIDError == nil,
                  nicknameNewError == nil,
                  phoneError == nil,
                  !consumerForm.faculty.isEmpty,
                  !consumerForm.department.isEmpty else {
                registrationError = "入力内容に誤りがあります。すべての項目を正しく入力してください。"
                return
            }
        } else if userType == .merchant {
            guard storeNameError == nil,
                  representativeLastNameKanjiError == nil,
                  representativeFirstNameKanjiError == nil,
                  representativeLastNameKanaError == nil,
                  representativeFirstNameKanaError == nil,
                  representativeStudentIDError == nil,
                  phoneError == nil else {
                registrationError = "入力内容に誤りがあります。すべての項目を正しく入力してください。"
                return
            }
        }

        isRegistering = true
        registrationError = nil
        isEmailVerificationSent = false
        isEmailVerified = false

        do {
            let email = userType == .consumer ? consumerForm.email : merchantForm.email
            let password = userType == .consumer ? consumerForm.password : merchantForm.password
            let authResult = try await Auth.auth().createUser(withEmail: email, password: password)
            if Task.isCancelled { return }
            let user = authResult.user

            if userType == .consumer {
                guard let birthDate = assembledBirthDate() else {
                    isRegistering = false
                    registrationError = "生年月日が正しくありません。正しい日付を選択してください。"
                    return
                }

                let fullPhoneNumber = "\(countryCodes.indices.contains(consumerForm.countryCodeIndex) ? countryCodes[consumerForm.countryCodeIndex].code : "+81")\(strippedPhoneNumber(consumerForm.phoneNumber))"

                // Prepare consumer profile with only non-empty optional fields (avoid optionals in payload)
                var consumerProfile: [String: Any] = [
                    "uid": user.uid,
                    "email": consumerForm.email,
                    "userID": consumerForm.userID,
                    "nickname": consumerForm.nicknameNew,
                    "birthDate": formattedISODate(birthDate),
                    "studentID": consumerForm.studentID,
                    "phoneNumber": fullPhoneNumber
                ]
                if !consumerForm.lastNameKanji.isEmpty { consumerProfile["lastNameKanji"] = consumerForm.lastNameKanji }
                if !consumerForm.firstNameKanji.isEmpty { consumerProfile["firstNameKanji"] = consumerForm.firstNameKanji }
                if !consumerForm.lastNameKana.isEmpty { consumerProfile["lastNameKana"] = consumerForm.lastNameKana }
                if !consumerForm.firstNameKana.isEmpty { consumerProfile["firstNameKana"] = consumerForm.firstNameKana }
                if !consumerForm.faculty.isEmpty { consumerProfile["faculty"] = consumerForm.faculty }
                if !consumerForm.department.isEmpty { consumerProfile["department"] = consumerForm.department }

                let userTypeString = "consumer"

                let result = try await Functions.functions(region: "asia-northeast1").httpsCallable("registerUser").call([
                    "userType": userTypeString,
                    "profile": consumerProfile
                ])
                _ = result.data
                if Task.isCancelled { return }

            } else if userType == .merchant {
                let fullPhoneNumberM = "\(countryCodes.indices.contains(merchantForm.countryCodeIndex) ? countryCodes[merchantForm.countryCodeIndex].code : "+81")\(strippedPhoneNumber(merchantForm.phoneNumber))"

                var merchantProfile: [String: Any] = [
                    "uid": user.uid,
                    "email": merchantForm.email,
                    "userID": merchantForm.userID,
                    "phoneNumber": fullPhoneNumberM
                ]
                if !merchantForm.storeName.isEmpty { merchantProfile["storeName"] = merchantForm.storeName }
                if !merchantForm.bankName.isEmpty { merchantProfile["bankName"] = merchantForm.bankName }
                if !merchantForm.branchName.isEmpty { merchantProfile["branchName"] = merchantForm.branchName }
                if !merchantForm.bankAccountType.isEmpty { merchantProfile["bankAccountType"] = merchantForm.bankAccountType }
                if !merchantForm.accountNumber.isEmpty { merchantProfile["accountNumber"] = merchantForm.accountNumber }
                if !merchantForm.accountHolder.isEmpty { merchantProfile["accountHolder"] = merchantForm.accountHolder }
                if !merchantForm.representativeLastNameKanji.isEmpty { merchantProfile["representativeLastNameKanji"] = merchantForm.representativeLastNameKanji }
                if !merchantForm.representativeFirstNameKanji.isEmpty { merchantProfile["representativeFirstNameKanji"] = merchantForm.representativeFirstNameKanji }
                if !merchantForm.representativeLastNameKana.isEmpty { merchantProfile["representativeLastNameKana"] = merchantForm.representativeLastNameKana }
                if !merchantForm.representativeFirstNameKana.isEmpty { merchantProfile["representativeFirstNameKana"] = merchantForm.representativeFirstNameKana }
                if !merchantForm.representativeStudentID.isEmpty { merchantProfile["representativeStudentID"] = merchantForm.representativeStudentID }

                let userTypeString = "merchant"

                let result = try await Functions.functions(region: "asia-northeast1").httpsCallable("registerUser").call([
                    "userType": userTypeString,
                    "profile": merchantProfile
                ])
                _ = result.data
                if Task.isCancelled { return }
            }

            try await user.sendEmailVerification()
            if Task.isCancelled { return }
            isEmailVerificationSent = true
            isEmailVerified = false

            // --- ここでオンボーディング完了フラグをセット ---
            UserDefaults.standard.set(true, forKey: "hasCompletedOnboarding")
            // 新規登録完了時にオンボーディングを終了状態にする

            NotificationCenter.default.post(name: Notification.Name("UserDidSignIn"), object: nil)

            isRegistering = false

        } catch let error as NSError {
            isRegistering = false
            let message = error.localizedDescription
            registrationError = message
        }
    }
    
    private func resendEmailVerification() {
        guard let user = Auth.auth().currentUser else {
            resendVerificationMessage = "認証メールの再送に失敗しました。再度お試しください。"
            return
        }
        user.sendEmailVerification { error in
            DispatchQueue.main.async {
                if let error = error {
                    resendVerificationMessage = "認証メールの再送に失敗しました。時間を置いて再度お試しください。エラー: \(error.localizedDescription)"
                } else {
                    resendVerificationMessage = "認証メールを再送しました。メールをご確認ください。"
                }
            }
        }
    }

    private func validateAllInputs() {
        validateEmail()
        validatePassword()
        validatePasswordConfirm()
        validateUserID()

        if !agreeTerms {
            registrationError = "利用規約に同意してください。"
        } else {
            registrationError = nil
        }

        if userType == .consumer {
            validateLastNameKanji()
            validateFirstNameKanji()
            validateLastNameKana()
            validateFirstNameKana()
            validateBirthDate()
            validateStudentID()
            validateNicknameNew()
            validatePhoneNumber()

            if consumerForm.facultyTouched && consumerForm.faculty.isEmpty {
                registrationError = "学部を選択してください。"
            } else if consumerForm.departmentTouched && consumerForm.department.isEmpty {
                registrationError = "学科を選択してください。"
            }
        } else if userType == .merchant {
            validateStoreName()
            validateRepresentativeLastNameKanji()
            validateRepresentativeFirstNameKanji()
            validateRepresentativeLastNameKana()
            validateRepresentativeFirstNameKana()
            validateRepresentativeStudentID()
            validatePhoneNumber()
        }
    }

    private func validateUserID() {
        let userID = userType == .consumer ? consumerForm.userID : merchantForm.userID
        let forbiddenIDs: Set<String> = [
            "admin", "root", "system", "support", "test", "user", "staff", "null", "none", "me", "self", "guest"
        ]
        if userID.isEmpty {
            userIDError = "※ ユーザーIDを入力してください。"
        } else if userID.count < 6 || userID.count > 20 {
            userIDError = "※ ユーザーIDは6〜20文字の半角英数字で入力してください。"
        } else if userID.range(of: "^[A-Za-z0-9]+$", options: .regularExpression) == nil {
            userIDError = "※ ユーザーIDは6〜20文字の半角英数字で入力してください。"
        } else if forbiddenIDs.contains(userID.lowercased()) {
            userIDError = "※ 使用できない単語が含まれています。別のIDを選択してください。"
        } else {
            userIDError = nil
        }
    }

    private func validateEmail() {
        let email = userType == .consumer ? consumerForm.email : merchantForm.email
        if email.isEmpty {
            emailError = "※ メールアドレスを入力してください。"
        } else if !isValidEmail(email) {
            emailError = "※ 有効なメールアドレスを入力してください。"
        } else {
            emailError = nil
        }
    }

    private func validatePassword() {
        let password = userType == .consumer ? consumerForm.password : merchantForm.password
        passwordError = password.count < 8 ? "※ パスワードは8文字以上で入力してください。" : nil
    }

    private func validatePasswordConfirm() {
        let password = userType == .consumer ? consumerForm.password : merchantForm.password
        let confirm = userType == .consumer ? consumerForm.passwordConfirm : merchantForm.passwordConfirm
        passwordConfirmError = (confirm != password) ? "※ パスワードが一致しません。" : nil
    }

    private func validateLastNameKanji() {
        let lastNameKanji = consumerForm.lastNameKanji
        lastNameKanjiError = userType == .consumer && lastNameKanji.isEmpty ? "※ 姓を入力してください。" : nil
    }

    private func validateFirstNameKanji() {
        let firstNameKanji = consumerForm.firstNameKanji
        firstNameKanjiError = userType == .consumer && firstNameKanji.isEmpty ? "※ 名を入力してください。" : nil
    }

    private func validateLastNameKana() {
        let lastNameKana = consumerForm.lastNameKana
        lastNameKanaError = userType == .consumer && lastNameKana.isEmpty ? "※ セイをカタカナで入力してください。" : nil
    }

    private func validateFirstNameKana() {
        let firstNameKana = consumerForm.firstNameKana
        firstNameKanaError = userType == .consumer && firstNameKana.isEmpty ? "※ メイをカタカナで入力してください。" : nil
    }

    private func validateBirthDate() {
        if consumerForm.birthYear == Strings.birthYearPlaceholder || consumerForm.birthMonth == Strings.birthMonthPlaceholder || consumerForm.birthDay == Strings.birthDayPlaceholder {
            birthDateError = nil
        } else if let date = assembledBirthDate() {
            birthDateError = isValidBirthDate(date) ? nil : "※ 青学ペイは18歳以上の方のみご利用いただけます。"
        } else {
            birthDateError = "※ 有効な日付を入力してください。"
        }
    }

    private func validateStudentID() {
        let studentID = consumerForm.studentID
        let filtered = studentID.filter(\.isNumber)
        studentIDError = (filtered.count == 8) ? nil : "※ 学生番号は8桁の数字で入力してください。"
    }

    private func validateStoreName() {
        let storeName = merchantForm.storeName
        storeNameError = userType == .merchant && storeName.isEmpty ? "※ クラブ・サークル名を入力してください。" : nil
    }

    private func validateBankName() {
        bankNameError = nil
    }

    private func validateBranchName() {
        branchNameError = nil
    }

    private func validateAccountType() {
        accountTypeError = nil
    }

    private func validateAccountNumber() {
        let accountNumber = merchantForm.accountNumber
        if accountNumber.isEmpty {
            accountNumberError = nil
        } else {
            let filtered = accountNumber.filter(\.isNumber)
            accountNumberError = (filtered.count >= 6 && filtered.count <= 10) ? nil : "※ 有効な口座番号を入力してください（6〜10桁）。"
        }
    }

    private func validateAccountHolder() {
        accountHolderError = nil
    }

    private func validateRepresentativeLastNameKanji() {
        let name = merchantForm.representativeLastNameKanji
        representativeLastNameKanjiError = userType == .merchant && name.isEmpty ? "※ 姓を入力してください。" : nil
    }

    private func validateRepresentativeFirstNameKanji() {
        let name = merchantForm.representativeFirstNameKanji
        representativeFirstNameKanjiError = userType == .merchant && name.isEmpty ? "※ 名を入力してください。" : nil
    }

    private func validateRepresentativeLastNameKana() {
        let name = merchantForm.representativeLastNameKana
        representativeLastNameKanaError = userType == .merchant && name.isEmpty ? "※ セイをカタカナで入力してください。" : nil
    }

    private func validateRepresentativeFirstNameKana() {
        let name = merchantForm.representativeFirstNameKana
        representativeFirstNameKanaError = userType == .merchant && name.isEmpty ? "※ メイをカタカナで入力してください。" : nil
    }

    private func validateRepresentativeStudentID() {
        let studentID = merchantForm.representativeStudentID
        let filtered = studentID.filter(\.isNumber)
        representativeStudentIDError = userType == .merchant && (filtered.count == 8) ? nil : "※ 学生番号は8桁の数字で入力してください。"
    }

    private func validateNicknameNew() {
        let nicknameNew = consumerForm.nicknameNew
        if userType == .consumer {
            if nicknameNew.isEmpty {
                nicknameNewError = "※ ニックネームを入力してください。"
            } else if nicknameNew.count > 12 {
                nicknameNewError = "※ ニックネームは12文字以内で入力してください。"
            } else {
                nicknameNewError = nil
            }
        } else {
            nicknameNewError = nil
        }
    }

    private func validatePhoneNumber() {
        let phoneNumber = userType == .consumer ? consumerForm.phoneNumber : merchantForm.phoneNumber
        let filtered = phoneNumber.filter(\.isNumber)
        phoneError = isValidPhoneNumber(filtered) ? nil : "※ 有効な電話番号を入力してください。"
    }

    private func checkEmailVerification() {
        guard let user = Auth.auth().currentUser else { return }
        user.reload { error in
            if error != nil {
                registrationError = "メール認証の確認中に問題が発生しました。時間をおいて再度お試しください。"
                return
            }
            isEmailVerified = user.isEmailVerified
            if isEmailVerified {
                dismiss()
            } else {
                registrationError = "メール認証が完了していません。メールのリンクをご確認ください。"
            }
        }
    }

    private func signInUser() async {
        guard !isSigningIn else { return }
        isSigningIn = true
        signInError = nil

        do {
            let authResult = try await Auth.auth().signIn(withEmail: signInEmail, password: signInPassword)
            if Task.isCancelled { return }
            // Firestoreからユーザーデータ取得(例: AppUser初期化)
            do {
                let db = Firestore.firestore()
                let userDoc = try await db.collection("users").document(authResult.user.uid).getDocument()
                guard let data = userDoc.data() else {
                    throw NSError(domain: "", code: -1, userInfo: [NSLocalizedDescriptionKey: "ユーザーデータが見つかりません"])
                }
                // ここでAppUserの初期化を想定し、必須項目が欠落していればエラーとする例
                guard let userID = data["userID"] as? String, !userID.isEmpty else {
                    throw NSError(domain: "AppUserError", code: 1001, userInfo: [NSLocalizedDescriptionKey: "必須フィールド欠落"])
                }
                // 他のAppUser初期化チェックも必要に応じて実施可能

            } catch {
                signInError = "サインインできません。メールアドレスとパスワードを再度ご確認ください。"
                isSigningIn = false
                return
            }

            isSigningIn = false

            // --- サインイン後にオンボーディング完了フラグをセット ---
            UserDefaults.standard.set(true, forKey: "hasCompletedOnboarding")
            // サインイン完了時にオンボーディングを終了状態にする

            NotificationCenter.default.post(name: Notification.Name("UserDidSignIn"), object: nil)
            
            // navigationPath.removeLast() は削除して状態管理側で閉じるようにする

        } catch {
            if Task.isCancelled { return }
            isSigningIn = false
            let message = error.localizedDescription
            signInError = message
        }
    }

    private func isValidEmail(_ email: String) -> Bool {
        let emailRegEx = #"^[A-Z0-9a-z._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$"#
        return email.range(of: emailRegEx, options: .regularExpression) != nil
    }

    private func isValidBirthDate(_ date: Date) -> Bool {
        let now = Date()
        guard date <= now else { return false }
        guard let eighteenYearsAgo = Calendar.current.date(byAdding: .year, value: -18, to: now) else { return false }
        return date <= eighteenYearsAgo
    }

    private func isValidPhoneNumber(_ phone: String) -> Bool {
        let phoneRegEx = #"^\d{10,11}$"#
        return phone.range(of: phoneRegEx, options: .regularExpression) != nil
    }

    private func assembledBirthDate() -> Date? {
        guard let y = Int(consumerForm.birthYear), y >= 1900,
              let m = Int(consumerForm.birthMonth), (1...12).contains(m),
              let d = Int(consumerForm.birthDay), (1...31).contains(d) else {
            return nil
        }
        var components = DateComponents()
        components.year = y
        components.month = m
        components.day = d
        return Calendar.current.date(from: components)
    }
    
    private func formattedISODate(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withDashSeparatorInDate]
        return formatter.string(from: date)
    }
    
    // (3) assembledBirthDateISO() 追加: "yyyy-MM-dd"形式で返す
    private func assembledBirthDateISO() -> String? {
        guard let date = assembledBirthDate() else { return nil }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    private func strippedPhoneNumber(_ phone: String) -> String {
        if phone.hasPrefix("0") {
            return String(phone.dropFirst())
        }
        return phone
    }

    // Error properties for bindings
    @State private var emailError: String? = nil
    @State private var passwordError: String? = nil
    @State private var passwordConfirmError: String? = nil
    @State private var lastNameKanjiError: String? = nil
    @State private var firstNameKanjiError: String? = nil
    @State private var lastNameKanaError: String? = nil
    @State private var firstNameKanaError: String? = nil
    @State private var birthDateError: String? = nil
    @State private var studentIDError: String? = nil
    @State private var nicknameNewError: String? = nil
    @State private var phoneError: String? = nil

    @State private var storeNameError: String? = nil
    @State private var bankNameError: String? = nil
    @State private var branchNameError: String? = nil
    @State private var accountTypeError: String? = nil
    @State private var accountNumberError: String? = nil
    @State private var accountHolderError: String? = nil
    @State private var representativeLastNameKanjiError: String? = nil
    @State private var representativeFirstNameKanjiError: String? = nil
    @State private var representativeLastNameKanaError: String? = nil
    @State private var representativeFirstNameKanaError: String? = nil
    @State private var representativeStudentIDError: String? = nil

    @State private var userIDError: String? = nil
}

// MARK: - Constants & Extensions
private extension OnboardingView {
    enum Strings {
        static let birthYearPlaceholder = NSLocalizedString("年", comment: "")
        static let birthMonthPlaceholder = NSLocalizedString("月", comment: "")
        static let birthDayPlaceholder = NSLocalizedString("日", comment: "")
        static let placeholderEmail = NSLocalizedString("example@email.com", comment: "")
        static let hintPassword = NSLocalizedString("英数字8文字以上で入力してください", comment: "")
    }

    static let yearRange: [String] = {
        let currentYear = Calendar.current.component(.year, from: Date())
        let years = (1900...currentYear).map(String.init).reversed()
        return [Strings.birthYearPlaceholder] + years
    }()

    static let monthRange: [String] = [Strings.birthMonthPlaceholder] + (1...12).map(String.init)

    static let dayRange: [String] = [Strings.birthDayPlaceholder] + (1...31).map(String.init)
}

// The rest of the code (PasswordResetSheetView, refinedTextFieldApple, refinedSecureFieldApple, FieldRow, FieldRowPair) remains unchanged.

// MARK: - Checkbox View Added

struct Checkbox: View {
    @Binding var isChecked: Bool
    var label: String

    var body: some View {
        Button(action: { isChecked.toggle() }) {
            HStack(spacing: 8) {
                Image(systemName: isChecked ? "checkmark.square.fill" : "square")
                    .resizable()
                    .renderingMode(.template)
                    .foregroundColor(isChecked ? Color.accentColor : Color.secondary)
                    .frame(width: 24, height: 24)
                    .accessibilityLabel(isChecked ? "チェック済み" : "未チェック")
                Text(label)
                    .foregroundColor(.primary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(isChecked ? "オン" : "オフ")
        .accessibilityLabel(label)
    }
}

struct FieldRow: View {
    var title: String = ""
    var placeholder: String = ""
    @Binding var text: String
    var error: String? = nil
    var hint: String? = nil
    var onCommit: (() -> Void)? = nil
    var keyboardType: UIKeyboardType = .default
    var textContentType: UITextContentType? = nil
    var autocapitalization: UITextAutocapitalizationType = .none
    var isSecure: Bool = false
    var toggleSecure: (() -> Void)? = nil

    @Environment(\.colorScheme) private var envColorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.callout)
                .fontWeight(.bold)
                .foregroundColor(.secondary)
                .textCase(.uppercase)
                .padding(.leading, 4)
                .padding(.bottom, 6)

            if isSecure {
                refinedSecureField(
                    placeholder: placeholder,
                    text: $text,
                    textContentType: textContentType,
                    error: error,
                    suffix: toggleSecure != nil ? {
                        AnyView(
                            Button(action: { toggleSecure?() }) {
                                Image(systemName: (toggleSecure != nil && !isSecure) ? "eye.fill" : "eye.slash.fill")
                                    .foregroundColor(Color.secondary)
                                    .font(.title3)
                                    .contentShape(Rectangle())
                            }
                            .accessibilityLabel(isSecure ? "パスワードを表示" : "パスワードを非表示")
                        )
                    } : nil,
                    colorScheme: envColorScheme
                )
                .keyboardType(keyboardType)
            } else {
                refinedTextField(
                    placeholder: placeholder,
                    text: $text,
                    keyboardType: keyboardType,
                    textContentType: textContentType,
                    autocapitalization: autocapitalization,
                    error: error,
                    hint: hint,
                    suffix: toggleSecure != nil ? {
                        AnyView(
                            Button(action: { toggleSecure?() }) {
                                Image(systemName: (toggleSecure != nil && !isSecure) ? "eye.fill" : "eye.slash.fill")
                                    .foregroundColor(Color.secondary)
                                    .font(.title3)
                                    .contentShape(Rectangle())
                            }
                            .accessibilityLabel(isSecure ? "パスワードを表示" : "パスワードを非表示")
                        )
                    } : nil,
                    colorScheme: envColorScheme
                )
            }
        }
        .onSubmit {
            onCommit?()
        }
    }
}

struct FieldRowPair: View {
    var title: String = ""
    var firstTitle: String = ""
    @Binding var firstText: String
    var firstError: String? = nil
    var firstOnCommit: (() -> Void)? = nil
    var secondTitle: String = ""
    @Binding var secondText: String
    var secondError: String? = nil
    var secondOnCommit: (() -> Void)? = nil

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !title.isEmpty {
                Text(title)
                    .font(.callout)
                    .fontWeight(.bold)
                    .foregroundColor(.secondary)
                    .textCase(.uppercase)
                    .padding(.leading, 4)
                    .padding(.bottom, 6)
            }

            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 0) {
                    refinedTextField(
                        placeholder: firstTitle,
                        text: $firstText,
                        error: nil,
                        colorScheme: colorScheme
                    )
                    .onSubmit {
                        firstOnCommit?()
                    }
                }
                VStack(alignment: .leading, spacing: 0) {
                    refinedTextField(
                        placeholder: secondTitle,
                        text: $secondText,
                        error: nil,
                        colorScheme: colorScheme
                    )
                    .onSubmit {
                        secondOnCommit?()
                    }
                }
            }
            if let firstError = firstError {
                Text(firstError)
                    .font(.caption2)
                    .foregroundColor(.red)
                    .padding(.top, 2)
                    .padding(.leading, 4)
                    .fixedSize(horizontal: false, vertical: true)
            } else if let secondError = secondError {
                Text(secondError)
                    .font(.caption2)
                    .foregroundColor(.red)
                    .padding(.top, 2)
                    .padding(.leading, 4)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

@ViewBuilder
func refinedTextField(
    placeholder: String,
    text: Binding<String>,
    keyboardType: UIKeyboardType = .default,
    textContentType: UITextContentType? = nil,
    autocapitalization: UITextAutocapitalizationType = .sentences,
    error: String? = nil,
    hint: String? = nil,
    suffix: (() -> AnyView)? = nil,
    colorScheme: ColorScheme
) -> some View {

    let backgroundColor = colorScheme == .light ? Color.white : Color(.secondarySystemBackground)
    let strokeColor: Color = error != nil ? .red : (colorScheme == .dark ? Color.white.opacity(0.3) : Color.gray.opacity(0.35))

    VStack(alignment: .leading, spacing: 6) {
        ZStack(alignment: .trailing) {
            TextField(placeholder, text: text)
                .keyboardType(keyboardType)
                .textContentType(textContentType)
                .autocapitalization(autocapitalization)
                .padding(.vertical, 0)
                .padding(.horizontal, 16)
                .frame(height: 54)
                .background(backgroundColor)
                .cornerRadius(16)
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(strokeColor, lineWidth: 1.5)
                )
                .foregroundColor(Color.primary)
                .font(.body)
            if let suffix = suffix {
                suffix()
                    .padding(.trailing, 14)
            } else {
                EmptyView()
            }
        }
        if let hint = hint, error == nil {
            Text(hint)
                .font(.caption2)
                .foregroundColor(Color.secondary)
                .padding(.leading, 4)
        }
        if let error = error {
            Text(error)
                .font(.caption2)
                .foregroundColor(.red)
                .padding(.leading, 4)
        }
    }
    .fixedSize(horizontal: false, vertical: true)
}

@ViewBuilder
func refinedSecureField(
    placeholder: String,
    text: Binding<String>,
    textContentType: UITextContentType? = nil,
    error: String? = nil,
    suffix: (() -> AnyView)? = nil,
    colorScheme: ColorScheme
) -> some View {

    let backgroundColor = colorScheme == .light ? Color.white : Color(.secondarySystemBackground)
    let strokeColor: Color = error != nil ? .red : (colorScheme == .dark ? Color.white.opacity(0.3) : Color.gray.opacity(0.35))

    VStack(alignment: .leading, spacing: 6) {
        ZStack(alignment: .trailing) {
            SecureField(placeholder, text: text)
                .textContentType(textContentType)
                .padding(.vertical, 0)
                .padding(.horizontal, 16)
                .frame(height: 54)
                .background(backgroundColor)
                .cornerRadius(16)
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(strokeColor, lineWidth: 1.5)
                )
                .foregroundColor(Color.primary)
                .font(.body)
            if let suffix = suffix {
                suffix()
                    .padding(.trailing, 14)
            } else {
                EmptyView()
            }
        }
        if let error = error {
            Text(error)
                .font(.caption2)
                .foregroundColor(.red)
                .padding(.leading, 4)
        }
    }
    .fixedSize(horizontal: false, vertical: true)
}

struct PasswordResetSheetView: View {
    @Binding var showSheet: Bool
    @Environment(\.colorScheme) private var colorScheme
    @State private var email: String = ""
    @State private var isLoading: Bool = false
    @State private var errorMessage: String? = nil
    @State private var isSent: Bool = false
    
    var body: some View {
        NavigationStack {
            ZStack {
                Color(.systemGroupedBackground).ignoresSafeArea()
                VStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("パスワードリセット")
                            .font(.largeTitle)
                            .fontWeight(.bold)
                            .foregroundColor(Color.primary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 32)
                            .padding(.horizontal, 24)
                            .padding(.bottom, 8)

                        if isSent {
                            Text("リセット用メールを送信しました。メールの案内をご確認ください。")
                                .foregroundColor(Color.accentColor)
                                .font(.body)
                                .multilineTextAlignment(.leading)
                                .padding(.horizontal, 24)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.bottom, 10)
                        } else {
                            Text("ご登録のメールアドレスを入力してください。リセット用リンクをお送りします。")
                                .foregroundColor(Color.secondary)
                                .font(.body)
                                .lineSpacing(5)
                                .padding(.horizontal, 24)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.bottom, 10)
                        }
                    }

                    Spacer().frame(height: 12)
                    
                    if !isSent {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("メールアドレス")
                                .font(.callout)
                                .fontWeight(.bold)
                                .foregroundColor(.secondary)
                                .textCase(.uppercase)

                            refinedTextField(
                                placeholder: "example@email.com",
                                text: $email,
                                keyboardType: .emailAddress,
                                textContentType: .emailAddress,
                                autocapitalization: .none,
                                error: errorMessage,
                                colorScheme: colorScheme
                            )
                            .padding(.bottom, 2)
                        }
                        .padding(.horizontal, 24)

                        if let errorMessage = errorMessage {
                            Text(errorMessage)
                                .font(.caption2)
                                .foregroundColor(.red)
                                .padding(.horizontal, 24)
                                .padding(.bottom, 6)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }

                    Spacer().frame(height: 18)

                    if isSent {
                        Button(action: { showSheet = false }) {
                            Text("閉じる")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 52)
                        }
                        .background(Color.accentColor)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .padding(.horizontal, 24)
                        .padding(.top, 8)
                    } else {
                        Button(action: {
                            errorMessage = nil
                            isSent = false
                            if email.isEmpty {
                                errorMessage = "※ メールアドレスを入力してください。"
                            } else if !isValidEmail(email) {
                                errorMessage = "※ 有効なメールアドレスを入力してください。"
                            } else {
                                isLoading = true
                                Task {
                                    do {
                                        try await Auth.auth().sendPasswordReset(withEmail: email)
                                        isSent = true
                                    } catch {
                                        if let errCode = (error as NSError?)?.code, errCode == AuthErrorCode.userNotFound.rawValue {
                                            errorMessage = "このメールアドレスは登録されていません。"
                                        } else {
                                            errorMessage = "リセットメール送信に失敗しました。時間をおいて再度お試しください。"
                                        }
                                        isSent = false
                                    }
                                    isLoading = false
                                }
                            }
                        }) {
                            Group {
                                if isLoading {
                                    ProgressView()
                                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                } else {
                                    Text("リセットメール送信")
                                        .fontWeight(.semibold)
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background((email.isEmpty || isLoading) ? Color.gray.opacity(0.5) : Color.accentColor)
                            .foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                            .padding(.horizontal, 24)
                        }
                        .disabled(email.isEmpty || isLoading)
                    }
                    Spacer()
                }
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: { showSheet = false }) {
                        Image(systemName: "xmark")
                            .foregroundColor(Color.accentColor)
                            .font(.title3.weight(.semibold))
                    }
                    .accessibilityLabel("閉じる")
                }
            }
        }
    }

    private func isValidEmail(_ email: String) -> Bool {
        let emailRegEx = #"^[A-Z0-9a-z._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$"#
        return email.range(of: emailRegEx, options: .regularExpression) != nil
    }
}

