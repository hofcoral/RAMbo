//
//  RAMboApp.swift
//  RAMbo
//
//  Created by Hof Coral on 02/04/2026.
//

import SwiftUI
import CoreData

@main
struct RAMboApp: App {
    let persistenceController = PersistenceController.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(\.managedObjectContext, persistenceController.container.viewContext)
        }
    }
}
