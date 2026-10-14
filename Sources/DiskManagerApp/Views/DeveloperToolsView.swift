import SwiftUI
import DiskManagerCore

public struct DeveloperToolsView: View {
    @ObservedObject var appState: AppState
    @State private var showingConfirmation = false

    public var totalDevReclaimable: Int64 {
        appState.developerItems.reduce(0) { $0 + $1.selectedSize }
    }

    public var body: some View {
        VStack(spacing: 0) {
            headerBar

            Divider()

            if appState.isScanningDeveloper {
                VStack(spacing: 16) {
                    ProgressView().scaleEffect(1.3)
                    Text("Scanning Developer Caches...")
                        .font(.headline)
                    Text("Searching Xcode DerivedData, simulator caches, and node_modules.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if appState.developerItems.isEmpty {
                emptyDevView
            } else {
                ScrollView {
                    LazyVStack(spacing: 16) {
                        ForEach($appState.developerItems) { $item in
                            devItemCard(item: $item)
                        }
                    }
                    .padding(20)
                }
            }
        }
        .confirmationDialog(
            "Clean Developer Caches?",
            isPresented: $showingConfirmation,
            titleVisibility: .visible
        ) {
            Button("Clean Selected (\(ByteFormatter.format(totalDevReclaimable)))", role: .destructive) {
                Task {
                    await appState.executeDeveloperClean()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Selected developer build caches will be recycled safely to Trash. Your projects can rebuild or reinstall dependencies at any time.")
        }
    }

    private var headerBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("Developer Space Saver")
                    .font(.title2.bold())
                Text("Reclaim 10GB–100GB from Xcode DerivedData, simulators, and heavy node_modules.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }

            Spacer()

            if !appState.developerItems.isEmpty {
                VStack(alignment: .trailing, spacing: 4) {
                    Text("Reclaimable")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text(ByteFormatter.format(totalDevReclaimable))
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundColor(.accentColor)
                }
                .padding(.trailing, 16)

                Button(action: {
                    showingConfirmation = true
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "hammer.fill")
                        Text("Clean Dev Bloat")
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(totalDevReclaimable == 0 || appState.isCleaning)
            }

            Button(action: {
                Task {
                    await appState.scanDeveloperTools()
                }
            }) {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        }
        .padding(20)
        .background(Color(NSColor.controlBackgroundColor))
    }

    private func devItemCard(item: Binding<JunkItem>) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                Toggle("", isOn: item.isSelected)
                    .toggleStyle(.checkbox)
                    .labelsHidden()
                    .onChange(of: item.wrappedValue.isSelected) { newValue in
                        for idx in item.wrappedValue.files.indices {
                            item.wrappedValue.files[idx].isSelected = newValue
                        }
                    }

                Image(systemName: "hammer.circle.fill")
                    .font(.title2)
                    .foregroundColor(.accentColor)
                    .frame(width: 32)

                VStack(alignment: .leading, spacing: 3) {
                    Text(item.wrappedValue.title)
                        .font(.system(size: 15, weight: .semibold))
                    Text(item.wrappedValue.description)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text(item.wrappedValue.formattedTotalSize)
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                    Text("\(item.wrappedValue.fileCount) targets")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }

            DisclosureGroup("Inspect \(item.wrappedValue.fileCount) Artifacts") {
                VStack(spacing: 6) {
                    ForEach(item.files) { $file in
                        HStack {
                            Toggle("", isOn: $file.isSelected)
                                .toggleStyle(.checkbox)
                                .labelsHidden()

                            Image(systemName: "cube.box")
                                .font(.caption)
                                .foregroundColor(.secondary)

                            Text(file.name)
                                .font(.caption)
                                .lineLimit(1)
                                .truncationMode(.middle)

                            Spacer()

                            Text(file.formattedSize)
                                .font(.caption.monospacedDigit())
                                .foregroundColor(.secondary)
                        }
                        .padding(.vertical, 2)
                    }
                }
                .padding(.top, 6)
            }
            .font(.caption)
            .accentColor(.secondary)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(NSColor.cardBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.gray.opacity(0.12), lineWidth: 1)
        )
    }

    private var emptyDevView: some View {
        VStack(spacing: 16) {
            Image(systemName: "hammer")
                .font(.system(size: 48))
                .foregroundColor(.accentColor)
            Text("Developer Space Diagnostic")
                .font(.title3.bold())
            Text("Find gigs of Xcode build caches, simulators, and old node_modules.")
                .font(.subheadline)
                .foregroundColor(.secondary)

            Button("Scan Developer Storage") {
                Task {
                    await appState.scanDeveloperTools()
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
