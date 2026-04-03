//
//  ContentView.swift
//  RAMbo
//
//  Created by Hof Coral on 02/04/2026.
//

import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: ProcessStore

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 6) {
                Text(store.systemSample.menuBarTitle)
                    .font(.headline)
                Text(store.systemSample.memorySummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.horizontal, 10)
            .padding(.vertical, 10)

            Divider()

            HStack(spacing: 8) {
                Text("Apps")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(String(format: "%.1f%%", store.totalCPUPercent))
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .frame(width: 56, alignment: .trailing)
                Text(store.totalMemoryFormatted)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .frame(width: 86, alignment: .trailing)
                Color.clear
                    .frame(width: 14, height: 1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)

            Divider()

            if store.processes.isEmpty {
                ContentUnavailableView(
                    "No running apps",
                    systemImage: "chart.bar.xaxis",
                    description: Text("Regular macOS apps will appear here once they are running.")
                )
                .frame(width: 320, height: 180)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(store.processes.prefix(12))) { process in
                            ProcessRow(process: process) {
                                store.terminate(process)
                            }
                            .transition(.asymmetric(
                                insertion: .move(edge: .bottom).combined(with: .opacity),
                                removal: .move(edge: .top).combined(with: .opacity)
                            ))
                        }
                    }
                    .padding(.vertical, 6)
                }
                .frame(maxHeight: 420)
            }
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.82), value: store.processes.map(\.id))
    }
}

#Preview {
    ContentView()
        .environmentObject(ProcessStore.preview)
        .frame(width: 320)
}

private struct ProcessRow: View {
    let process: AppProcess
    let onTerminate: () -> Void

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 8) {
            Image(nsImage: process.icon)
                .resizable()
                .interpolation(.high)
                .frame(width: 20, height: 20)
                .cornerRadius(4)

            Text(process.name)
                .font(.system(size: 13))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

            Text(String(format: "%.1f%%", process.cpuPercent))
                .font(.system(size: 12, weight: .regular, design: .monospaced))
                .foregroundStyle(process.cpuPercent >= 80 ? .red : .primary)
                .frame(width: 56, alignment: .trailing)

            Text(process.memoryFormatted)
                .font(.system(size: 12, weight: .regular, design: .monospaced))
                .frame(width: 86, alignment: .trailing)

            Button(action: onTerminate) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Quit \(process.name)")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isHovered ? Color.white.opacity(0.06) : .clear)
                .shadow(
                    color: .black.opacity(isHovered ? 0.18 : 0),
                    radius: isHovered ? 10 : 0,
                    x: 0,
                    y: isHovered ? 4 : 0
                )
        )
        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.16)) {
                isHovered = hovering
            }
        }
    }
}
