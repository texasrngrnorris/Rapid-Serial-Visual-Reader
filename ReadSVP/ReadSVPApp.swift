//  ReadSVPApp.swift
//  ReadSVP
//  Created by Alex Boris on 2/22/26.

import SwiftUI
import CoreData

@main
struct ReadSVPApp: App {
    private static let useUITestSeed = ProcessInfo.processInfo.arguments.contains("-ReadSVP_UITestSeed")
    private let persistenceController = useUITestSeed ? PersistenceController.uitest() : PersistenceController.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(\.managedObjectContext, persistenceController.container.viewContext)
        }
    }
}
