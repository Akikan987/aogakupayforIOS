//
//  OnboardingView.swift
//  VWallet
//
//  Created by うーたん on 2025/03/13.
//

import SwiftUI
import FirebaseAuth
import FirebaseFirestore
import WebKit
import Foundation
import UIKit

enum BankAccountType: String, CaseIterable, Identifiable, Codable {
    case futsu // 普通
    case toza  // 当座
    var id: String { rawValue }
    var label: String {
        switch self {
        case .futsu: return "普通"
        case .toza: return "当座"
        }
    }
}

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
        var countryCodeIndex = 0
    }
    struct MerchantForm {
        var email = ""
        var password = ""
        var passwordConfirm = ""
        var storeName = ""
        var phoneNumber = ""
        var bankName = ""
        var branchName = ""
        var bankAccountType: BankAccountType = .futsu
        var accountNumber = ""
        var accountHolder = ""
        var representativeLastNameKanji = ""
        var representativeFirstNameKanji = ""
        var representativeLastNameKana = ""
        var representativeFirstNameKana = ""
        var representativeStudentID = ""
        var countryCodeIndex = 0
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

    // Sign In Sheet states replaced by navigation
    @State private var signInEmail: String = ""
    @State private var signInPassword: String = ""
    @State private var signInError: String? = nil
    @State private var isSigningIn: Bool = false
    @State private var showSignInPassword: Bool = false
    @State private var showPasswordResetSheet = false

    // Terms sheet
    @State private var showTermsSheet: Bool = false

    private let facultiesAndDepartments: [String: [String]] = [
        "文学部": ["英米文学科", "フランス文学科", "日本文学科", "史学科", "比較芸術学科"],
        "教育人間科学部": ["教育学科", "心理学科"],
        "経済学部": ["経済学科", "現代経済デザイン学科"],
        "法学部": ["法学科", "ヒューマンライツ学科"],
        "経営学部": ["経営学科", "マーケティング学科"],
        "国際政治経済学部": ["国際政治学科", "国際経済学科", "国際コミュニケーション学科"],
        "総合文化政策学部": ["総合文化政策学科"],
        "理工学部": ["物理科学科", "数理サイエンス学科", "化学・生命科学科", "電気電子工学科", "機械創造工学科", "経営システム工学科", "情報テクノロジー学科"],
        "社会情報学部": ["社会情報学科"],
        "地球社会共生学部": ["地球社会共生学科"],
        "コミュニティ人間科学部": ["コミュニティ人間科学科"]
    ]

    var departmentsForSelectedFaculty: [String] {
        facultiesAndDepartments[consumerForm.faculty] ?? []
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

                        Text("Aoyama Payで青山祭をもっと便利で賢く！")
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
                        Text("Aoyama Pay アカウントを作成")
                            .font(.largeTitle)
                            .fontWeight(.bold)
                            .foregroundColor(Color.primary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 24)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        Text("Aoyama Payは青山学院大学の関係者だけがご利用いただけます。")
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

                                Divider()
                                    .frame(height: 1.8)
                                    .background(colorScheme == .dark ? Color.white.opacity(0.10) : Color.gray.opacity(0.25))
                                    .padding(.vertical, 6)
                                    .padding(.horizontal, 24)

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

                                FieldRowPair(
                                    title: "氏名（漢字）",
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

                                    Menu {
                                        if !OnboardingView.facultyList.isEmpty {
                                            ForEach(OnboardingView.facultyList, id: \.self) { facultyName in
                                                Button {
                                                    consumerForm.faculty = facultyName
                                                    consumerForm.department = ""
                                                    consumerForm.facultyTouched = true
                                                } label: {
                                                    Text(facultyName)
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

                                if !consumerForm.faculty.isEmpty {
                                    VStack(alignment: .leading, spacing: 12) {
                                        Text("学科")
                                            .foregroundColor(.secondary)
                                            .font(.callout).bold()
                                            .textCase(.uppercase)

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
                                                        (consumerForm.facultyTouched && !consumerForm.faculty.isEmpty && consumerForm.department.isEmpty) ? Color.red :
                                                        (colorScheme == .dark ? Color.white.opacity(0.3) : Color.gray.opacity(0.35)),
                                                        lineWidth: 1.5
                                                    )
                                            )
                                        }
                                        if consumerForm.facultyTouched && !consumerForm.faculty.isEmpty && consumerForm.department.isEmpty {
                                            Text("※ 学科を選択してください。")
                                                .font(.caption2)
                                                .foregroundColor(.red)
                                                .padding(.top, 2)
                                                .padding(.leading, 2)
                                        }
                                    }
                                    .padding(.horizontal, 24)
                                    .padding(.bottom, 6)
                                }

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

                                    HStack(spacing: 8) {
                                        Picker(selection: $consumerForm.countryCodeIndex, label: Text(countryCodes.indices.contains(consumerForm.countryCodeIndex) ? countryCodes[consumerForm.countryCodeIndex].code : "+81")) {
                                            if countryCodes.isEmpty {
                                                Text("選択肢がありません")
                                            } else {
                                                ForEach(countryCodes.indices, id: \.self) { idx in
                                                    let country = countryCodes[idx]
                                                    Text("\(country.code)（\(country.name)）").tag(idx)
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
                                            error: phoneError,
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
                                    Text("電話番号 (ハイフンなし)")
                                        .foregroundColor(.secondary)
                                        .font(.callout).bold()
                                        .textCase(.uppercase)

                                    HStack(spacing: 8) {
                                        Picker(selection: $merchantForm.countryCodeIndex, label: Text(countryCodes.indices.contains(merchantForm.countryCodeIndex) ? countryCodes[merchantForm.countryCodeIndex].code : "+81")) {
                                            if countryCodes.isEmpty {
                                                Text("選択肢がありません")
                                            } else {
                                                ForEach(countryCodes.indices, id: \.self) { idx in
                                                    let country = countryCodes[idx]
                                                    Text("\(country.code)（\(country.name)）").tag(idx)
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
                                            text: $merchantForm.phoneNumber,
                                            keyboardType: .numberPad,
                                            autocapitalization: .none,
                                            error: phoneError,
                                            colorScheme: colorScheme
                                        )
                                        .onChange(of: merchantForm.phoneNumber) { _, _ in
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
                                .padding(.bottom, 6)

                                Divider()
                                    .frame(height: 1.8)
                                    .background(colorScheme == .dark ? Color.white.opacity(0.10) : Color.gray.opacity(0.25))
                                    .padding(.vertical, 6)
                                    .padding(.horizontal, 24)

                                VStack(alignment: .leading, spacing: 12) {
                                    Text("口座情報")
                                        .font(.headline)
                                        .padding(.bottom, 4)
                                        .padding(.horizontal, 24)

                                    Text("売上精算金を振込で受け取り希望の場合は、入力してください。")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                        .padding(.bottom, 8)
                                        .padding(.horizontal, 24)
                                }

                                // Updated account type and account number section
                                HStack(alignment: .top, spacing: 8) {
                                    VStack(alignment: .leading, spacing: 12) {
                                        Text("口座種別")
                                            .foregroundColor(.secondary)
                                            .font(.callout).bold()
                                            .textCase(.uppercase)

                                        Picker("口座種別", selection: $merchantForm.bankAccountType) {
                                            ForEach(BankAccountType.allCases) { type in
                                                Text(type.label).tag(type)
                                            }
                                        }
                                        .pickerStyle(.menu)
                                        .frame(width: 110)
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

                                        if let accountTypeError = accountTypeError {
                                            Text(accountTypeError)
                                                .font(.caption2)
                                                .foregroundColor(.red)
                                                .padding(.top, 2)
                                                .padding(.leading, 2)
                                        }
                                    }

                                    VStack(alignment: .leading, spacing: 12) {
                                        Text("口座番号")
                                            .foregroundColor(.secondary)
                                            .font(.callout).bold()
                                            .textCase(.uppercase)

                                        refinedTextField(
                                            placeholder: "口座番号を入力",
                                            text: $merchantForm.accountNumber,
                                            keyboardType: .numberPad,
                                            autocapitalization: .none,
                                            error: accountNumberError,
                                            colorScheme: colorScheme
                                        )
                                        .frame(height: 54)
                                        .onChange(of: merchantForm.accountNumber) { _, _ in
                                            validateAccountNumber()
                                        }
                                        .frame(maxWidth: .infinity)

                                        if let accountNumberError = accountNumberError {
                                            Text(accountNumberError)
                                                .font(.caption2)
                                                .foregroundColor(.red)
                                                .padding(.top, 2)
                                                .padding(.leading, 2)
                                        }
                                    }
                                }
                                .padding(.horizontal, 24)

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

                            Divider()
                                .frame(height: 1.8)
                                .background(colorScheme == .dark ? Color.white.opacity(0.10) : Color.gray.opacity(0.25))
                                .padding(.vertical, 6)
                                .padding(.horizontal, 24)

                            VStack(spacing: 6) {
                                HStack(alignment: .center, spacing: 12) {
                                    Button(action: {
                                        agreeTerms.toggle()
                                    }) {
                                        Image(systemName: agreeTerms ? "checkmark.square.fill" : "square")
                                            .foregroundColor(agreeTerms ? Color.accentColor : Color.secondary)
                                            .font(.title2)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(agreeTerms ? "利用規約に同意済みです" : "利用規約に同意していません")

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

                            Button(action: {
                                registrationError = nil
                                if userType == .consumer {
                                    consumerForm.facultyTouched = true
                                }
                                validateAllInputs()
                                if emailError == nil,
                                   passwordError == nil,
                                   passwordConfirmError == nil,
                                   agreeTerms,
                                   (userType == .consumer &&
                                    lastNameKanjiError == nil &&
                                    firstNameKanjiError == nil &&
                                    lastNameKanaError == nil &&
                                    firstNameKanaError == nil &&
                                    birthDateError == nil &&
                                    studentIDError == nil &&
                                    nicknameNewError == nil &&
                                    phoneError == nil &&
                                    !consumerForm.faculty.isEmpty && !consumerForm.department.isEmpty) ||
                                   (userType == .merchant &&
                                    storeNameError == nil &&
                                    representativeLastNameKanjiError == nil &&
                                    representativeFirstNameKanjiError == nil &&
                                    representativeLastNameKanaError == nil &&
                                    representativeFirstNameKanaError == nil &&
                                    representativeStudentIDError == nil &&
                                    phoneError == nil) {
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
                                .frame(maxWidth: .infinity)
                                .frame(height: 54)
                                .background(
                                    emailError == nil &&
                                    passwordError == nil &&
                                    passwordConfirmError == nil &&
                                    agreeTerms &&
                                    ((userType == .consumer &&
                                    lastNameKanjiError == nil &&
                                    firstNameKanjiError == nil &&
                                    lastNameKanaError == nil &&
                                    firstNameKanaError == nil &&
                                    birthDateError == nil &&
                                    studentIDError == nil &&
                                    nicknameNewError == nil &&
                                    phoneError == nil &&
                                    !consumerForm.faculty.isEmpty && !consumerForm.department.isEmpty) ||
                                    (userType == .merchant &&
                                    storeNameError == nil &&
                                    representativeLastNameKanjiError == nil &&
                                    representativeFirstNameKanjiError == nil &&
                                    representativeLastNameKanaError == nil &&
                                    representativeFirstNameKanaError == nil &&
                                    representativeStudentIDError == nil &&
                                    phoneError == nil))
                                    ? Color.accentColor : Color.gray.opacity(0.5)
                                )
                                .foregroundColor(Color.white)
                                .cornerRadius(16)
                                .shadow(color: Color.black.opacity(0.15), radius: 8, x: 0, y: 4)
                                .padding(.horizontal, 24)
                            }
                            .disabled(isRegistering ||
                                      !(emailError == nil &&
                                      passwordError == nil &&
                                      passwordConfirmError == nil &&
                                      agreeTerms &&
                                      ((userType == .consumer &&
                                        lastNameKanjiError == nil &&
                                        firstNameKanjiError == nil &&
                                        lastNameKanaError == nil &&
                                        firstNameKanaError == nil &&
                                        birthDateError == nil &&
                                        studentIDError == nil &&
                                        nicknameNewError == nil &&
                                        phoneError == nil &&
                                        !consumerForm.faculty.isEmpty && !consumerForm.department.isEmpty) ||
                                       (userType == .merchant &&
                                        storeNameError == nil &&
                                        representativeLastNameKanjiError == nil &&
                                        representativeFirstNameKanjiError == nil &&
                                        representativeLastNameKanaError == nil &&
                                        representativeFirstNameKanaError == nil &&
                                        representativeStudentIDError == nil &&
                                        phoneError == nil))))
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
                    error: signInError == "サインインに失敗しました。メールアドレスとパスワードをご確認ください。" ? signInError : nil,
                    colorScheme: colorScheme
                )
                .padding(.bottom, 2)
            }
            .padding(.horizontal, 24)

            if let signInError = signInError, signInError == "サインインに失敗しました。メールアドレスとパスワードをご確認ください。" {
                Text(signInError)
                    .font(.caption2)
                    .foregroundColor(.red)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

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
                        error: signInError == "サインインに失敗しました。メールアドレスとパスワードをご確認ください。" ? signInError : nil,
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
                        error: signInError == "サインインに失敗しました。メールアドレスとパスワードをご確認ください。" ? signInError : nil,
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

            Spacer().frame(height: 24)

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

    private func registerUserAndSendVerification() async {
        guard !isRegistering else { return }
        validateAllInputs()
        guard emailError == nil,
              passwordError == nil,
              passwordConfirmError == nil,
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

            let db = Firestore.firestore()

            if userType == .consumer {
                guard let birthDate = assembledBirthDate() else {
                    isRegistering = false
                    registrationError = "生年月日が正しくありません。"
                    return
                }

                let phoneNumberFull = "\(countryCodes.indices.contains(consumerForm.countryCodeIndex) ? countryCodes[consumerForm.countryCodeIndex].code : "+81")\(strippedPhoneNumber(consumerForm.phoneNumber))"

                let userData: [String: Any] = [
                    "uid": user.uid,
                    "email": consumerForm.email,
                    "nickname": consumerForm.nicknameNew,
                    "lastNameKanji": consumerForm.lastNameKanji,
                    "firstNameKanji": consumerForm.firstNameKanji,
                    "lastNameKana": consumerForm.lastNameKana,
                    "firstNameKana": consumerForm.firstNameKana,
                    "birthDate": Timestamp(date: birthDate),
                    "studentID": consumerForm.studentID,
                    "faculty": consumerForm.faculty,
                    "department": consumerForm.department,
                    "phoneNumber": phoneNumberFull,
                    "createdAt": Timestamp(date: Date()),
                    "userType": "consumer"
                ]

                try await db.collection("users").document(user.uid).setData(userData)
                if Task.isCancelled { return }

            } else if userType == .merchant {
                let phoneNumberFull = "\(countryCodes.indices.contains(merchantForm.countryCodeIndex) ? countryCodes[merchantForm.countryCodeIndex].code : "+81")\(strippedPhoneNumber(merchantForm.phoneNumber))"

                let userData: [String: Any] = [
                    "uid": user.uid,
                    "email": merchantForm.email,
                    "storeName": merchantForm.storeName,
                    "bankName": merchantForm.bankName,
                    "branchName": merchantForm.branchName,
                    "accountType": merchantForm.bankAccountType.rawValue,
                    "accountNumber": merchantForm.accountNumber,
                    "accountHolder": merchantForm.accountHolder,
                    "representativeLastNameKanji": merchantForm.representativeLastNameKanji,
                    "representativeFirstNameKanji": merchantForm.representativeFirstNameKanji,
                    "representativeLastNameKana": merchantForm.representativeLastNameKana,
                    "representativeFirstNameKana": merchantForm.representativeFirstNameKana,
                    "representativeStudentID": merchantForm.representativeStudentID,
                    "phoneNumber": phoneNumberFull,
                    "createdAt": Timestamp(date: Date()),
                    "userType": "merchant"
                ]

                try await db.collection("users").document(user.uid).setData(userData)
                if Task.isCancelled { return }
            }

            try await user.sendEmailVerification()
            if Task.isCancelled { return }
            isEmailVerificationSent = true
            isEmailVerified = false

            NotificationCenter.default.post(name: Notification.Name("UserDidSignIn"), object: nil)

            isRegistering = false

        } catch {
            isRegistering = false
            if let errCode = (error as NSError?)?.code {
                registrationError = (errCode == AuthErrorCode.emailAlreadyInUse.rawValue) ?
                    "このメールアドレスは既に登録されています。" :
                    "登録処理中に問題が発生しました。時間をおいて再度お試しください。"
            } else {
                registrationError = "登録処理中に問題が発生しました。時間をおいて再度お試しください。"
            }
        }
    }

    private func validateAllInputs() {
        validateEmail()
        validatePassword()
        validatePasswordConfirm()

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
            } else if consumerForm.facultyTouched && !consumerForm.faculty.isEmpty && consumerForm.department.isEmpty {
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
        passwordError = password.count < 6 ? "※ パスワードは6文字以上で入力してください。" : nil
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
            birthDateError = isValidBirthDate(date) ? nil : "※ 18歳以上の有効な生年月日を入力してください。"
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
                registrationError = "メール認証が完了していません。メールのリンクを確認してください。"
            }
        }
    }

    private func signInUser() async {
        guard !isSigningIn else { return }
        isSigningIn = true
        signInError = nil

        do {
            try await Auth.auth().signIn(withEmail: signInEmail, password: signInPassword)
            if Task.isCancelled { return }
            isSigningIn = false

            NotificationCenter.default.post(name: Notification.Name("UserDidSignIn"), object: nil)

            navigationPath.removeLast()
        } catch {
            if Task.isCancelled { return }
            isSigningIn = false
            signInError = "サインインに失敗しました。メールアドレスとパスワードをご確認ください。"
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

    static let facultyList: [String] = [
        "文学部",
        "教育人間科学部",
        "経済学部",
        "法学部",
        "経営学部",
        "国際政治経済学部",
        "総合文化政策学部",
        "理工学部",
        "社会情報学部",
        "地球社会共生学部",
        "コミュニティ人間科学部"
    ]
}

// The rest of the code (PasswordResetSheetView, refinedTextFieldApple, refinedSecureFieldApple, FieldRow, FieldRowPair) remains unchanged.

// MARK: - Minimal Input Field and Sheet Stubs for Onboarding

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
        VStack(alignment: .leading, spacing: 12) {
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
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.callout)
                .fontWeight(.bold)
                .foregroundColor(.secondary)
                .textCase(.uppercase)
                .padding(.leading, 4)
                .padding(.bottom, 6)

            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    refinedTextField(
                        placeholder: firstTitle,
                        text: $firstText,
                        error: firstError,
                        colorScheme: colorScheme
                    )
                    .onSubmit {
                        firstOnCommit?()
                    }
                }
                VStack(alignment: .leading, spacing: 12) {
                    refinedTextField(
                        placeholder: secondTitle,
                        text: $secondText,
                        error: secondError,
                        colorScheme: colorScheme
                    )
                    .onSubmit {
                        secondOnCommit?()
                    }
                }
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

    VStack(alignment: .leading, spacing: 12) {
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
                .padding(.top, 2)
        } else {
            EmptyView()
        }
        if let error = error {
            Text(error)
                .font(.caption2)
                .foregroundColor(.red)
                .padding(.leading, 4)
                .padding(.top, 2)
        } else {
            EmptyView()
        }
    }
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

    VStack(alignment: .leading, spacing: 12) {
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
                .padding(.top, 2)
        } else {
            EmptyView()
        }
    }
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

