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
                    ProgressView().scaleEffect(1.2)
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
                    LazyVStack(spacing: 14) {
                        ForEach($appState.developerItems) { $item in
                            devItemCard(item: $item)
                        }
                    }
                    .padding(20)
                }
            }
        }
    }

    private var headerBar: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(LinearGradient(colors: [Color.indigo, Color.purple], startPoint: .top, endPoint: .bottom))
                    .frame(width: 38, height: 38)
                    .shadow(color: Color.indigo.opacity(0.25), radius: 3, y: 1)
                Image(systemName: "hammer.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.white)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("Developer Tools")
                    .font(.title3.bold())
                Text("Clean Xcode build data, simulator runtimes, and unused package caches.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }

            Spacer()

            if !appState.developerItems.isEmpty {
                VStack(alignment: .trailing, spacing: 2) {
                    Text("Reclaimable")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    Text(ByteFormatter.format(totalDevReclaimable))
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(.accentColor)
                }
                .padding(.trailing, 12)

                Button(action: {
                    appState.requestDeveloperCleanConfirmation()
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "trash.fill")
                        Text("Clean Selected")
                            .fontWeight(.semibold)
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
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
            .controlSize(.regular)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(Color(NSColor.windowBackgroundColor))
    }

    private func devItemCard(item: Binding<JunkItem>) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Toggle("", isOn: item.isSelected)
                    .toggleStyle(.checkbox)
                    .labelsHidden()
                    .onChange(of: item.wrappedValue.isSelected) { newValue in
                        for idx in item.wrappedValue.files.indices {
                            item.wrappedValue.files[idx].isSelected = newValue
                        }
                    }

                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.indigo.opacity(0.12))
                        .frame(width: 32, height: 32)
                    Image(systemName: "hammer.fill")
                        .font(.system(size: 14))
                        .foregroundColor(.indigo)
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(item.wrappedValue.title)
                            .font(.system(size: 14, weight: .semibold))

                        Text(item.wrappedValue.safetyLevel.rawValue)
                            .font(.system(size: 9, weight: .bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(
                                Capsule()
                                    .fill(item.wrappedValue.safetyLevel == .safe ? Color.green.opacity(0.18) : Color.orange.opacity(0.18))
                            )
                            .foregroundColor(item.wrappedValue.safetyLevel == .safe ? .green : .orange)
                    }

                    Text(item.wrappedValue.description)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text(item.wrappedValue.formattedTotalSize)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text("\(item.wrappedValue.fileCount) targets")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }

            DisclosureGroup("Inspect Developer Build Folders (\(item.wrappedValue.fileCount))") {
                VStack(spacing: 6) {
                    ForEach(item.files) { $file in
                        HStack {
                            Toggle("", isOn: $file.isSelected)
                                .toggleStyle(.checkbox)
                                .labelsHidden()

                            Image(systemName: "folder")
                                .font(.caption2)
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
                .padding(.horizontal, 4)
            }
            .font(.caption)
            .accentColor(.secondary)
        }
        .padding(14)
        .appleCardStyle(cornerRadius: 12)
    }

    private var emptyDevView: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(Color.indigo.opacity(0.12))
                    .frame(width: 72, height: 72)
                Image(systemName: "hammer.fill")
                    .font(.system(size: 34))
                    .foregroundColor(.indigo)
            }

            Text("Developer Storage Optimizer")
                .font(.title3.bold())
            Text("Find gigabytes of Xcode build caches, simulators, and old node_modules.")
                .font(.subheadline)
                .foregroundColor(.secondary)

            Button("Scan Developer Storage") {
                Task {
                    await appState.scanDeveloperTools()
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.regular)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
