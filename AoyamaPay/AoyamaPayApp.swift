//
//  AoyamaPayApp.swift
//  AoyamaPay
//
//  Created by 金殷基 on 2025/07/15.
//

import SwiftUI
import Firebase

@main
struct AoyamaPayApp: App {
    init() {
        FirebaseApp.configure()
    }
    
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
