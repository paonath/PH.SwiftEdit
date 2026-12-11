import Foundation
import SwiftEditCore
import SwiftUI

#if os(macOS)

/// Zed-neutral Master-Detail `Snippet Manager` modal sheet with auto-focused full-text frontmatter search, keyboard `↑`/`↓`/`Return` navigation, inline `Edit`/`Trash` row actions, `+ New Snippet…` CTA, and an on-demand right-hand template inspector (`REQ-005`, `REQ-007`, `UI-001`, `UI-010`).
@MainActor
public struct SnippetManagerSheetView: View {
    public let model: SwiftEditWorkbenchModel
    public let palette: PurpleThemePalette
    @FocusState private var searchFocused: Bool
    @State private var hoveredName: String?

    public init(model: SwiftEditWorkbenchModel, palette: PurpleThemePalette) {
        self.model = model
        self.palette = palette
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if model.snippetController.newSnippetPromptState != nil {
                NewSnippetNameFormView(model: model, palette: palette)
            } else {
                headerBar
                searchBar
                masterDetailContent
                footerBar
            }
        }
        .padding(20)
        .frame(minWidth: model.snippetController.newSnippetPromptState != nil ? 480 : 740,
               minHeight: model.snippetController.newSnippetPromptState != nil ? 220 : 480)
        .purpleModalSheetChrome(palette: palette)
        .onAppear { DispatchQueue.main.async { searchFocused = true } }
        .alert("Move Snippet to Trash?", isPresented: deleteConfirmationBinding) {
            Button("Move to Trash", role: .destructive) { _ = model.confirmPendingSnippetDelete() }
            Button("Cancel", role: .cancel) { model.cancelPendingSnippetDelete() }
        } message: {
            Text(model.snippetController.managerState?.pendingDeleteSnippetName ?? "")
        }
    }
}

private extension SnippetManagerSheetView {
    var headerBar: some View {
        let total = model.cachedSnippets.count
        let filtered = model.snippetController.managerState?.results.count ?? 0
        let countLabel = filtered == total ? "\(total)" : "\(filtered) / \(total)"
        return HStack(spacing: 10) {
            AppIconView(.braces, size: 16)
                .foregroundStyle(palette.chromeAccent.swiftUIColor)
            Text("Snippet Manager")
                .appFont(.title3, weight: .semibold)
                .foregroundStyle(palette.chromeForeground.swiftUIColor)
            Text(verbatim: countLabel)
                .appFont(.caption, weight: .medium, monospaced: true)
                .foregroundStyle(palette.secondaryForeground.swiftUIColor)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(palette.badgeSurface.swiftUIColor, in: RoundedRectangle(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(palette.hairlineBorder.swiftUIColor))
            Spacer()
            Button {
                _ = model.presentNewSnippetPrompt()
            } label: {
                HStack(spacing: 5) {
                    AppIconView(.filePlus, size: 13)
                    Text("New Snippet…")
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(palette.activeControlFill.swiftUIColor)
            .accessibilityLabel("Create new snippet")
        }
    }

    var searchBar: some View {
        let query = model.snippetController.managerState?.searchQuery ?? ""
        return HStack(spacing: 6) {
            AppIconView(.search, size: 13)
                .foregroundStyle(palette.secondaryForeground.swiftUIColor)
            TextField("Search name, description, variable, or any YAML frontmatter property…", text: searchBinding)
                .textFieldStyle(.plain)
                .appFont(.callout)
                .focused($searchFocused)
                .onSubmit { _ = model.editSelectedSnippetFromManager() }
                .onKeyPress(.downArrow) { model.moveSnippetManagerSelection(by: 1); return .handled }
                .onKeyPress(.upArrow) { model.moveSnippetManagerSelection(by: -1); return .handled }
                .accessibilityLabel("Search snippets across frontmatter")
            if !query.isEmpty {
                Button {
                    model.updateSnippetManagerSearchQuery("")
                } label: {
                    AppIconView(.closeCircle, size: 13).minimumHitTarget(20)
                }
                .buttonStyle(.plain)
                .foregroundStyle(palette.secondaryForeground.swiftUIColor)
                .accessibilityLabel("Clear snippet search")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(palette.editorCanvasBackground.swiftUIColor, in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(palette.hairlineBorder.swiftUIColor))
    }

    @ViewBuilder
    var masterDetailContent: some View {
        let entries = model.snippetController.managerState?.results ?? []
        if entries.isEmpty {
            emptyStateView
        } else {
            HStack(alignment: .top, spacing: 12) {
                masterListPane(entries: entries)
                SnippetInspectorPaneView(model: model, palette: palette)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    var emptyStateView: some View {
        let hasQuery = !(model.snippetController.managerState?.searchQuery ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return VStack(alignment: .center, spacing: 10) {
            AppIconView(.braces, size: 22)
                .foregroundStyle(palette.secondaryForeground.swiftUIColor)
            Text(hasQuery ? "No snippets match your search." : "No snippets saved in ~/.SwiftEdit/snippets yet.")
                .appFont(.callout, weight: .medium)
                .foregroundStyle(palette.chromeForeground.swiftUIColor)
            Text("Create a Markdown snippet with YAML frontmatter and typed {{variables}} to reuse across documents.")
                .appFont(.caption)
                .foregroundStyle(palette.secondaryForeground.swiftUIColor)
            Button {
                _ = model.presentNewSnippetPrompt()
            } label: {
                HStack(spacing: 5) {
                    AppIconView(.plus, size: 12)
                    Text("New Snippet…")
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(palette.activeControlFill.swiftUIColor)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.badgeSurface.swiftUIColor.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(palette.hairlineBorder.swiftUIColor))
    }

    func masterListPane(entries: [SnippetCacheEntry]) -> some View {
        let selectedName = model.snippetController.managerState?.selectedSnippetName
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(entries) { entry in
                        masterRow(entry: entry, isSelected: entry.name == selectedName)
                            .id(entry.name)
                    }
                }
                .padding(6)
            }
            .frame(width: 285)
            .frame(maxHeight: .infinity)
            .background(palette.badgeSurface.swiftUIColor.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(palette.hairlineBorder.swiftUIColor))
            .onChange(of: selectedName) { _, target in
                if let target { proxy.scrollTo(target, anchor: .center) }
            }
        }
    }

    func masterRow(entry: SnippetCacheEntry, isSelected: Bool) -> some View {
        let isHovered = hoveredName == entry.name
        let slugFile = (try? SnippetTemplateCodec.filenameFromName(entry.name)) ?? "\(entry.name).md"
        let rowBg: Color = isSelected
            ? palette.accentSoftSurface.swiftUIColor
            : (isHovered ? palette.badgeSurface.swiftUIColor : Color.clear)
        let borderColor: Color = isSelected
            ? palette.chromeAccent.swiftUIColor.opacity(0.75)
            : Color.clear

        return HStack(alignment: .center, spacing: 8) {
            AppIconView(.fileText, size: 14)
                .foregroundStyle(isSelected ? palette.chromeAccent.swiftUIColor : palette.secondaryForeground.swiftUIColor)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: entry.name)
                    .appFont(.callout, weight: .semibold)
                    .foregroundStyle(palette.chromeForeground.swiftUIColor)
                    .lineLimit(1)
                Text(verbatim: slugFile)
                    .appFont(.caption2, monospaced: true)
                    .foregroundStyle(palette.secondaryForeground.swiftUIColor)
                    .lineLimit(1)
                if !entry.description.isEmpty {
                    Text(verbatim: entry.description)
                        .appFont(.caption)
                        .foregroundStyle(palette.secondaryForeground.swiftUIColor)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            HStack(spacing: 4) {
                Button {
                    _ = model.editSnippetFromManager(named: entry.name)
                } label: {
                    Text("Edit").appFont(.caption, weight: .medium)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .accessibilityLabel("Edit snippet \(entry.name)")

                Button(role: .destructive) {
                    model.requestDeleteSnippetFromManager(named: entry.name)
                } label: {
                    AppIconView(.minusCircle, size: 13)
                        .foregroundStyle(Color.red.opacity(0.85))
                        .minimumHitTarget(22)
                }
                .buttonStyle(.plain)
                .help("Move \(entry.name) to Trash")
                .accessibilityLabel("Delete snippet \(entry.name)")
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(rowBg, in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(borderColor, lineWidth: 1))
        .contentShape(Rectangle())
        .onHover { inside in
            hoveredName = inside ? entry.name : (hoveredName == entry.name ? nil : hoveredName)
        }
        .onTapGesture(count: 2) {
            _ = model.editSnippetFromManager(named: entry.name)
        }
        .onTapGesture {
            _ = model.selectSnippetInManager(named: entry.name)
        }
    }

    var footerBar: some View {
        HStack {
            AppIconView(.folder, size: 12)
                .foregroundStyle(palette.secondaryForeground.swiftUIColor)
            Text(verbatim: "~/.SwiftEdit/snippets")
                .appFont(.caption, monospaced: true)
                .foregroundStyle(palette.secondaryForeground.swiftUIColor)
            Text("· ↑/↓ Select · ↩ Edit in Editor")
                .appFont(.caption)
                .foregroundStyle(palette.secondaryForeground.swiftUIColor)
            Spacer()
            Button("Close") { model.dismissSnippetManager() }
                .keyboardShortcut(.cancelAction)
        }
    }

    var searchBinding: Binding<String> {
        Binding(
            get: { model.snippetController.managerState?.searchQuery ?? "" },
            set: { model.updateSnippetManagerSearchQuery($0) }
        )
    }

    var deleteConfirmationBinding: Binding<Bool> {
        Binding(
            get: { model.snippetController.managerState?.pendingDeleteSnippetName != nil },
            set: { if !$0 { model.cancelPendingSnippetDelete() } }
        )
    }
}

/// Right-hand inspector pane inside `SnippetManagerSheetView` rendering the selected snippet's filename, description, typed variables, raw template body, and quick actions (`REQ-005`, `UI-001`, `UI-010`).
@MainActor
struct SnippetInspectorPaneView: View {
    let model: SwiftEditWorkbenchModel
    let palette: PurpleThemePalette

    var body: some View {
        let state = model.snippetController.managerState
        VStack(alignment: .leading, spacing: 10) {
            if let doc = state?.selectedPreview {
                inspectorHeader(document: doc, filename: state?.selectedFilename)
                inspectorVariablesSection(variables: doc.variables)
                inspectorBodyPreview(bodyText: doc.body)
                inspectorActionsRow(document: doc)
            } else {
                Text(verbatim: state?.previewErrorMessage ?? "Select a snippet to inspect its frontmatter variables and Markdown template.")
                    .appFont(.callout)
                    .foregroundStyle(palette.secondaryForeground.swiftUIColor)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(palette.badgeSurface.swiftUIColor.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(palette.hairlineBorder.swiftUIColor))
    }

    private func inspectorHeader(document: SnippetDocument, filename: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(verbatim: document.name)
                    .appFont(.headline, weight: .semibold)
                    .foregroundStyle(palette.chromeForeground.swiftUIColor)
                Spacer()
                if let filename {
                    Text(verbatim: filename)
                        .appFont(.caption, monospaced: true)
                        .foregroundStyle(palette.chromeAccent.swiftUIColor)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(palette.accentSoftSurface.swiftUIColor, in: RoundedRectangle(cornerRadius: 4))
                }
            }
            Text(verbatim: document.description.isEmpty ? "No description set in frontmatter." : document.description)
                .appFont(.caption)
                .foregroundStyle(palette.secondaryForeground.swiftUIColor)
                .lineLimit(2)
        }
    }

    @ViewBuilder
    private func inspectorVariablesSection(variables: [SnippetVariableDefinition]) -> some View {
        if variables.isEmpty {
            Text("Variables: none (static snippet)")
                .appFont(.caption2, weight: .medium)
                .foregroundStyle(palette.secondaryForeground.swiftUIColor)
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(variables) { variable in
                        HStack(spacing: 4) {
                            Text(verbatim: "{{\(variable.name)}}")
                                .appFont(.caption2, weight: .semibold, monospaced: true)
                                .foregroundStyle(palette.chromeForeground.swiftUIColor)
                            Text(verbatim: variable.type.rawValue)
                                .appFont(.caption2, monospaced: true)
                                .foregroundStyle(palette.chromeAccent.swiftUIColor)
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(palette.editorCanvasBackground.swiftUIColor, in: RoundedRectangle(cornerRadius: 4))
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(palette.hairlineBorder.swiftUIColor))
                    }
                }
            }
        }
    }

    private static let previewCharacterLimit = 8_000

    private func inspectorBodyPreview(bodyText: String) -> some View {
        ScrollView {
            // SwiftUI lays out a Text in one pass: a 1 MiB template would stall the sheet.
            Text(verbatim: bodyText.isEmpty ? "(Empty Markdown template body)" : String(bodyText.prefix(Self.previewCharacterLimit)))
                .appFont(.caption, monospaced: true)
                .foregroundStyle(bodyText.isEmpty ? palette.secondaryForeground.swiftUIColor : palette.editorCanvasText.swiftUIColor)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .padding(10)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.editorCanvasBackground.swiftUIColor, in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(palette.hairlineBorder.swiftUIColor))
    }

    private func inspectorActionsRow(document: SnippetDocument) -> some View {
        HStack(spacing: 8) {
            Button(role: .destructive) {
                model.requestDeleteSnippetFromManager(named: document.name)
            } label: {
                HStack(spacing: 4) {
                    AppIconView(.minusCircle, size: 12)
                    Text("Move to Trash")
                }
            }
            .buttonStyle(.bordered)
            .tint(Color.red)
            .accessibilityLabel("Move \(document.name) to Trash")

            Spacer()

            if model.canManageOrInsertSnippets {
                Button {
                    _ = model.insertSelectedSnippetFromManager()
                } label: {
                    HStack(spacing: 4) {
                        AppIconView(.braces, size: 12)
                        Text("Insert Here")
                    }
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("Insert snippet \(document.name) into active tab")
            }

            Button {
                _ = model.editSnippetFromManager(named: document.name)
            } label: {
                HStack(spacing: 4) {
                    AppIconView(.fileText, size: 12)
                    Text("Edit in Editor")
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(palette.activeControlFill.swiftUIColor)
            .accessibilityLabel("Open \(document.name) in Markdown editor")
        }
    }
}

/// Standalone modal sheet wrapping `NewSnippetNameFormView` when `New Snippet…` is invoked outside `Snippet Manager` (`REQ-007`, `UI-001`, `UI-010`).
@MainActor
public struct NewSnippetNameSheetView: View {
    public let model: SwiftEditWorkbenchModel
    public let palette: PurpleThemePalette

    public init(model: SwiftEditWorkbenchModel, palette: PurpleThemePalette) {
        self.model = model
        self.palette = palette
    }

    public var body: some View {
        NewSnippetNameFormView(model: model, palette: palette)
            .padding(20)
            .frame(width: 480)
            .purpleModalSheetChrome(palette: palette)
    }
}

/// Name-first `New Snippet…` form showing live `<kebab-name>.md` derivation, collision guard, and direct Markdown editor handoff (`REQ-007`, `UI-001`, `UI-010`).
@MainActor
struct NewSnippetNameFormView: View {
    let model: SwiftEditWorkbenchModel
    let palette: PurpleThemePalette
    @FocusState private var nameFocused: Bool

    var body: some View {
        let prompt = model.snippetController.newSnippetPromptState
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                AppIconView(.filePlus, size: 16)
                    .foregroundStyle(palette.chromeAccent.swiftUIColor)
                Text("New Snippet")
                    .appFont(.title3, weight: .semibold)
                    .foregroundStyle(palette.chromeForeground.swiftUIColor)
                Spacer()
            }

            Text("Enter a snippet name — SwiftEdit will create a Markdown file with YAML frontmatter in ~/.SwiftEdit/snippets and open it in the editor:")
                .appFont(.callout)
                .foregroundStyle(palette.secondaryForeground.swiftUIColor)

            TextField("e.g. template sql", text: nameBinding)
                .textFieldStyle(.roundedBorder)
                .appFont(.body)
                .focused($nameFocused)
                .onSubmit { _ = model.commitNewSnippetAndEdit() }
                .accessibilityLabel("New snippet name")

            if let previewFile = prompt?.derivedFilenamePreview {
                Text(verbatim: "File: ~/.SwiftEdit/snippets/\(previewFile)")
                    .appFont(.caption, monospaced: true)
                    .foregroundStyle(palette.chromeAccent.swiftUIColor)
            }

            if let err = prompt?.validationError {
                Text(verbatim: err)
                    .appFont(.caption)
                    .foregroundStyle(Color.red)
            }

            HStack(spacing: 8) {
                if prompt?.collidingSnippetName != nil {
                    Button("Open Existing Snippet") {
                        _ = model.openExistingSnippetFromCollision()
                    }
                    .buttonStyle(.bordered)
                }
                Spacer()
                Button(model.snippetController.managerState != nil ? "Back" : "Cancel") {
                    model.cancelNewSnippetPrompt()
                }
                .keyboardShortcut(.cancelAction)

                Button("Create & Edit") {
                    _ = model.commitNewSnippetAndEdit()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .tint(palette.activeControlFill.swiftUIColor)
            }
        }
        .onAppear { DispatchQueue.main.async { nameFocused = true } }
    }

    private var nameBinding: Binding<String> {
        Binding(
            get: { model.snippetController.newSnippetPromptState?.name ?? "" },
            set: { newValue in
                model.snippetController.newSnippetPromptState?.name = newValue
                model.snippetController.newSnippetPromptState?.collidingSnippetName = nil
                model.snippetController.newSnippetPromptState?.validationError = nil
            }
        )
    }
}

/// Guided modal dialog prompting for variable identifier and `SnippetVariableType` (with one-click reuse chips for already-declared frontmatter variables), registering `- <VarName>: <type>` in YAML frontmatter and inserting `{{<VarName>}}` at the editor caret (`REQ-008`, `UI-001`, `UI-010`).
@MainActor
public struct InsertSnippetVariableSheetView: View {
    public let model: SwiftEditWorkbenchModel
    public let palette: PurpleThemePalette
    @FocusState private var variableNameFocused: Bool

    public init(model: SwiftEditWorkbenchModel, palette: PurpleThemePalette) {
        self.model = model
        self.palette = palette
    }

    public var body: some View {
        let wizard = model.snippetController.insertVariableWizardState
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                AppIconView(.code, size: 16)
                    .foregroundStyle(palette.chromeAccent.swiftUIColor)
                Text("Insert Variable Here")
                    .appFont(.title3, weight: .semibold)
                    .foregroundStyle(palette.chromeForeground.swiftUIColor)
                Spacer()
            }

            Text("Define or reuse a typed template variable — it will be registered in YAML frontmatter and inserted as {{name}} at the cursor:")
                .appFont(.callout)
                .foregroundStyle(palette.secondaryForeground.swiftUIColor)

            if let existing = wizard?.existingVariables, !existing.isEmpty {
                existingVariablesChips(existing)
            }

            HStack(alignment: .bottom, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Variable Name")
                        .appFont(.caption, weight: .semibold)
                        .foregroundStyle(palette.secondaryForeground.swiftUIColor)
                    TextField("e.g. TableName", text: variableNameBinding)
                        .textFieldStyle(.roundedBorder)
                        .appFont(.body, monospaced: true)
                        .focused($variableNameFocused)
                        .onSubmit { _ = model.commitInsertVariableHere() }
                        .accessibilityLabel("Template variable name")
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Type")
                        .appFont(.caption, weight: .semibold)
                        .foregroundStyle(palette.secondaryForeground.swiftUIColor)
                    Picker("Variable Type", selection: variableTypeBinding) {
                        ForEach(SnippetVariableType.allCases, id: \.self) { kind in
                            Text(verbatim: kind.rawValue).tag(kind)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 130)
                    .accessibilityLabel("Template variable type")
                }
            }

            livePreviewBanner(wizard: wizard)

            if let err = wizard?.validationError {
                Text(verbatim: err)
                    .appFont(.caption)
                    .foregroundStyle(Color.red)
            }

            HStack {
                Spacer()
                Button("Cancel") { model.cancelInsertVariableHere() }
                    .keyboardShortcut(.cancelAction)
                Button("Insert Variable") { _ = model.commitInsertVariableHere() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .tint(palette.activeControlFill.swiftUIColor)
            }
        }
        .padding(20)
        .frame(width: 500)
        .purpleModalSheetChrome(palette: palette)
        .onAppear { DispatchQueue.main.async { variableNameFocused = true } }
    }

    private func existingVariablesChips(_ existing: [SnippetVariableDefinition]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Declared in Frontmatter (click to reuse)")
                .appFont(.caption, weight: .semibold)
                .foregroundStyle(palette.secondaryForeground.swiftUIColor)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(existing) { variable in
                        Button {
                            model.selectExistingVariableInWizard(variable)
                        } label: {
                            HStack(spacing: 4) {
                                Text(verbatim: "{{\(variable.name)}}")
                                    .appFont(.caption, weight: .medium, monospaced: true)
                                Text(verbatim: variable.type.rawValue)
                                    .appFont(.caption2, monospaced: true)
                                    .foregroundStyle(palette.chromeAccent.swiftUIColor)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(palette.badgeSurface.swiftUIColor, in: RoundedRectangle(cornerRadius: 5))
                            .overlay(RoundedRectangle(cornerRadius: 5).stroke(palette.hairlineBorder.swiftUIColor))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Reuse variable \(variable.name) of type \(variable.type.rawValue)")
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func livePreviewBanner(wizard: InsertSnippetVariableWizardState?) -> some View {
        let trimmed = (wizard?.variableName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let typeRaw = (wizard?.variableType ?? .text).rawValue
        let previewToken = trimmed.isEmpty ? "{{VarName}}" : "{{\(trimmed)}}"
        let previewYAML = trimmed.isEmpty ? "- VarName: \(typeRaw)" : "- \(trimmed): \(typeRaw)"
        HStack(spacing: 8) {
            Text(verbatim: "Cursor: \(previewToken)")
                .appFont(.caption, monospaced: true)
                .foregroundStyle(palette.chromeForeground.swiftUIColor)
            Spacer()
            Text(verbatim: "Frontmatter: \(previewYAML)")
                .appFont(.caption, monospaced: true)
                .foregroundStyle(palette.chromeAccent.swiftUIColor)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(palette.badgeSurface.swiftUIColor.opacity(0.55), in: RoundedRectangle(cornerRadius: 6))
    }

    private var variableNameBinding: Binding<String> {
        Binding(
            get: { model.snippetController.insertVariableWizardState?.variableName ?? "" },
            set: {
                model.snippetController.insertVariableWizardState?.variableName = $0
                model.snippetController.insertVariableWizardState?.validationError = nil
            }
        )
    }

    private var variableTypeBinding: Binding<SnippetVariableType> {
        Binding(
            get: { model.snippetController.insertVariableWizardState?.variableType ?? .text },
            set: { model.snippetController.insertVariableWizardState?.variableType = $0 }
        )
    }
}

#endif
