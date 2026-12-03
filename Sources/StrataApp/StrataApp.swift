import AppKit
import QuickLookUI
import SwiftUI
import StrataCore

final class StrataAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        if let brandIcon = StrataTheme.loadBrandIcon() {
            NSApp.applicationIconImage = brandIcon
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
struct StrataApp: App {
    @NSApplicationDelegateAdaptor(StrataAppDelegate.self) private var appDelegate
    @State private var viewModel = StrataViewModel()

    var body: some Scene {
        WindowGroup("Strata") {
            ContentView(viewModel: viewModel)
                .frame(minWidth: 1020, minHeight: 640)
        }
        .defaultSize(width: 1280, height: 800)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Target Folder...") {
                    viewModel.targetSingleFolder()
                }
                .keyboardShortcut("o", modifiers: .command)

                Button("Scan Everything (Home)") {
                    viewModel.switchToScanEverythingHome()
                }
                .keyboardShortcut("h", modifiers: [.command, .shift])

                Button("Rescan Indexed Folders") {
                    viewModel.rescan(incremental: true)
                }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(viewModel.config.rootFolderPaths.isEmpty)
            }

            CommandGroup(after: .sidebar) {
                Button("Toggle Inspector") {
                    viewModel.showInspector.toggle()
                }
                .keyboardShortcut("i", modifiers: .command)

                Button("Toggle Filters") {
                    viewModel.showFiltersBar.toggle()
                }
                .keyboardShortcut("f", modifiers: [.command, .shift])
            }

            CommandGroup(after: .textEditing) {
                Button("Fuzzy Search") {
                    viewModel.triggerSearchFocus()
                }
                .keyboardShortcut("f", modifiers: .command)

                Button("Select All Results") {
                    viewModel.selectAllVisible()
                }
                .keyboardShortcut("a", modifiers: .command)
            }

            CommandGroup(replacing: .undoRedo) {
                Button("Undo Move to Trash") {
                    viewModel.undoLastTrash()
                }
                .keyboardShortcut("z", modifiers: .command)
                .disabled(!viewModel.canUndoTrash)
            }

            CommandMenu("Categories") {
                Button("All Files") {
                    viewModel.selectedScope = .allFiles
                }
                .keyboardShortcut("0", modifiers: .command)

                ForEach(FileCategory.allCases) { category in
                    Button(category.displayName) {
                        viewModel.selectedScope = .category(category)
                    }
                    .keyboardShortcut(KeyEquivalent(category.shortcutKey), modifiers: .command)
                }
            }

            CommandMenu("File Actions") {
                Button("Quick Look") {
                    viewModel.quickLookSelected()
                }
                .disabled(viewModel.selectedFiles.isEmpty)

                Button("Reveal in Finder") {
                    FileActionsService.shared.revealInFinder(viewModel.selectedFiles.map(\.url))
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(viewModel.selectedFiles.isEmpty)

                Button("Copy File Path") {
                    let urls = viewModel.selectedFiles.map(\.url)
                    FileActionsService.shared.copyPaths(urls)
                    viewModel.showToast("Copied \(urls.count) path(s)")
                }
                .keyboardShortcut("c", modifiers: [.command, .shift])
                .disabled(viewModel.selectedFiles.isEmpty)

                Divider()

                Button("Move Selected to Trash...") {
                    viewModel.requestTrash(viewModel.selectedFiles)
                }
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(viewModel.selectedFiles.isEmpty)
            }
        }

        Settings {
            SettingsView(viewModel: viewModel)
        }
    }
}
