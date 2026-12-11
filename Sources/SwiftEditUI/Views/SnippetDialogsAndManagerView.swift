import Foundation
import SwiftEditCore
import SwiftUI

#if os(macOS)

/// Two-step modal sheet collecting snippet `name` (with collision confirmation) in step 1 and YAML frontmatter (`description` + typed `variables`) in step 2 (`REQ-004`, `UI-001`, `UI-010`).
@MainActor
public struct SaveAsSnippetSheetView: View {
    public let model: SwiftEditWorkbenchModel
    public let palette: PurpleThemePalette

    public init(model: SwiftEditWorkbenchModel, palette: PurpleThemePalette) {
        self.model = model
        self.palette = palette
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                AppIconView(.saveAs, size: 16)
                    .foregroundStyle(palette.chromeAccent.swiftUIColor)
                Text("Save as Snippet")
                    .appFont(.title3, weight: .semibold)
                    .foregroundStyle(palette.chromeForeground.swiftUIColor)
                Spacer()
            }
            if let wizard = model.snippetController.saveWizardState {
                wizardContent(wizard)
            }
        }
        .padding(20)
        .frame(width: 500)
        .purpleModalSheetChrome(palette: palette)
    }

    @ViewBuilder
    private func wizardContent(_ wizard: SaveAsSnippetWizardState) -> some View {
        switch wizard.step {
        case .enterName:
            stepOneNameView(wizard)
        case .confirmOverwrite:
            overwriteConfirmView(wizard)
        case .editFrontmatter:
            stepTwoFrontmatterView(wizard)
        }
    }

    private func stepOneNameView(_ wizard: SaveAsSnippetWizardState) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Step 1 of 2 — Enter the snippet name (saved in ~/.SwiftEdit/snippets):")
                .appFont(.callout)
                .foregroundStyle(palette.secondaryForeground.swiftUIColor)
            TextField("e.g. note della spesa", text: nameBinding)
                .textFieldStyle(.roundedBorder)
                .appFont(.body)
                .onSubmit { _ = model.advanceSaveAsSnippetStepOne() }
                .accessibilityLabel("Snippet name")
            if let previewFile = try? SnippetTemplateCodec.filenameFromName(wizard.name) {
                Text(verbatim: "File: ~/.SwiftEdit/snippets/\(previewFile)")
                    .appFont(.caption, monospaced: true)
                    .foregroundStyle(palette.secondaryForeground.swiftUIColor)
            }
            if let err = wizard.validationError {
                Text(verbatim: err)
                    .appFont(.caption)
                    .foregroundStyle(Color.red)
            }
            HStack {
                Spacer()
                Button("Cancel") { model.cancelSaveAsSnippet() }
                    .keyboardShortcut(.cancelAction)
                Button("Next…") { _ = model.advanceSaveAsSnippetStepOne() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .tint(palette.activeControlFill.swiftUIColor)
            }
        }
    }

    private func overwriteConfirmView(_ wizard: SaveAsSnippetWizardState) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("A snippet named \"\(wizard.name)\" already exists in ~/.SwiftEdit/snippets. Do you want to overwrite it?")
                .appFont(.callout)
                .foregroundStyle(palette.chromeForeground.swiftUIColor)
            HStack {
                Spacer()
                Button("Back") { model.cancelSaveAsSnippetOverwrite() }
                    .keyboardShortcut(.cancelAction)
                Button("Overwrite & Continue") { model.confirmSaveAsSnippetOverwrite() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .tint(palette.activeControlFill.swiftUIColor)
            }
        }
    }

    private func stepTwoFrontmatterView(_ wizard: SaveAsSnippetWizardState) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Step 2 of 2 — Configure frontmatter description and variable types:")
                .appFont(.callout)
                .foregroundStyle(palette.secondaryForeground.swiftUIColor)
            VStack(alignment: .leading, spacing: 4) {
                Text("Description")
                    .appFont(.caption, weight: .semibold)
                    .foregroundStyle(palette.secondaryForeground.swiftUIColor)
                TextField("Purpose of this snippet", text: descriptionBinding)
                    .textFieldStyle(.roundedBorder)
                    .appFont(.body)
                    .accessibilityLabel("Snippet description")
            }
            variablesEditorSection(wizard)
            if let err = wizard.validationError {
                Text(verbatim: err)
                    .appFont(.caption)
                    .foregroundStyle(Color.red)
            }
            HStack {
                Button("Add Variable") { appendVariableRow() }
                    .buttonStyle(.bordered)
                Spacer()
                Button("Cancel") { model.cancelSaveAsSnippet() }
                    .keyboardShortcut(.cancelAction)
                Button("Save Snippet") { _ = model.commitSaveAsSnippet() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .tint(palette.activeControlFill.swiftUIColor)
            }
        }
    }

    private func variablesEditorSection(_ wizard: SaveAsSnippetWizardState) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Variables ({{var-name}})")
                .appFont(.caption, weight: .semibold)
                .foregroundStyle(palette.secondaryForeground.swiftUIColor)
            if wizard.variables.isEmpty {
                Text("No variables declared.")
                    .appFont(.caption)
                    .foregroundStyle(palette.secondaryForeground.swiftUIColor)
            } else {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(Array(wizard.variables.enumerated()), id: \.offset) { idx, variable in
                            variableEditorRow(index: idx, variable: variable)
                        }
                    }
                }
                .frame(maxHeight: 160)
            }
        }
    }

    private func variableEditorRow(index: Int, variable: SnippetVariableDefinition) -> some View {
        HStack(spacing: 8) {
            TextField("VarName", text: variableNameBinding(at: index))
                .textFieldStyle(.roundedBorder)
                .appFont(.callout, monospaced: true)
                .accessibilityLabel("Variable name \(index + 1)")
            Picker("Type", selection: variableTypeBinding(at: index)) {
                ForEach(SnippetVariableType.allCases, id: \.self) { kind in
                    Text(verbatim: kind.rawValue).tag(kind)
                }
            }
            .labelsHidden()
            .frame(width: 120)
            .accessibilityLabel("Type for variable \(variable.name)")
            Button(action: { removeVariableRow(at: index) }) {
                AppIconView(.minusCircle, size: 14)
                    .foregroundStyle(palette.secondaryForeground.swiftUIColor)
                    .minimumHitTarget()
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove variable \(variable.name)")
        }
    }
}

private extension SaveAsSnippetSheetView {
    var nameBinding: Binding<String> {
        Binding(
            get: { model.snippetController.saveWizardState?.name ?? "" },
            set: { model.snippetController.saveWizardState?.name = $0 }
        )
    }

    var descriptionBinding: Binding<String> {
        Binding(
            get: { model.snippetController.saveWizardState?.descriptionText ?? "" },
            set: { model.snippetController.saveWizardState?.descriptionText = $0 }
        )
    }

    func variableNameBinding(at index: Int) -> Binding<String> {
        Binding(
            get: {
                guard let vars = model.snippetController.saveWizardState?.variables, index < vars.count else { return "" }
                return vars[index].name
            },
            set: { newValue in
                guard model.snippetController.saveWizardState?.variables.indices.contains(index) == true else { return }
                model.snippetController.saveWizardState?.variables[index].name = newValue
            }
        )
    }

    func variableTypeBinding(at index: Int) -> Binding<SnippetVariableType> {
        Binding(
            get: {
                guard let vars = model.snippetController.saveWizardState?.variables, index < vars.count else { return .text }
                return vars[index].type
            },
            set: { newType in
                guard model.snippetController.saveWizardState?.variables.indices.contains(index) == true else { return }
                model.snippetController.saveWizardState?.variables[index].type = newType
            }
        )
    }

    func appendVariableRow() {
        let nextIndex = (model.snippetController.saveWizardState?.variables.count ?? 0) + 1
        model.snippetController.saveWizardState?.variables.append(
            SnippetVariableDefinition(name: "Var\(nextIndex)", type: .text)
        )
    }

    func removeVariableRow(at index: Int) {
        guard model.snippetController.saveWizardState?.variables.indices.contains(index) == true else { return }
        model.snippetController.saveWizardState?.variables.remove(at: index)
    }
}

/// Modal dialog prompting typed values (`text`, `date`, `datetime`, `bool`) and `remove empty var` before inserting a snippet template body (`REQ-006`, `UI-001`, `UI-010`).
@MainActor
public struct InsertSnippetVariablesSheetView: View {
    public let model: SwiftEditWorkbenchModel
    public let palette: PurpleThemePalette

    public init(model: SwiftEditWorkbenchModel, palette: PurpleThemePalette) {
        self.model = model
        self.palette = palette
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                AppIconView(.braces, size: 16)
                    .foregroundStyle(palette.chromeAccent.swiftUIColor)
                Text(verbatim: "Insert Snippet — \(model.snippetController.insertPromptState?.document.name ?? "")")
                    .appFont(.title3, weight: .semibold)
                    .foregroundStyle(palette.chromeForeground.swiftUIColor)
                Spacer()
            }

            if let desc = model.snippetController.insertPromptState?.document.description, !desc.isEmpty {
                Text(verbatim: desc)
                    .appFont(.caption)
                    .foregroundStyle(palette.secondaryForeground.swiftUIColor)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    let fields = model.snippetController.insertPromptState?.fields ?? []
                    ForEach(Array(fields.enumerated()), id: \.element.id) { idx, field in
                        variableControlRow(index: idx, field: field)
                    }
                }
            }
            .frame(maxHeight: 240)

            Toggle("Remove empty var", isOn: removeEmptyBinding)
                .appFont(.callout)
                .foregroundStyle(palette.chromeForeground.swiftUIColor)
                .accessibilityLabel("Remove empty variables from inserted snippet text")

            HStack {
                Spacer()
                Button("Cancel") { model.cancelInsertSnippetVariables() }
                    .keyboardShortcut(.cancelAction)
                Button("Insert Snippet") { _ = model.confirmInsertSnippetVariables() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .tint(palette.activeControlFill.swiftUIColor)
            }
        }
        .padding(20)
        .frame(width: 500)
        .purpleModalSheetChrome(palette: palette)
    }

    @ViewBuilder
    private func variableControlRow(index: Int, field: SnippetVariableInputField) -> some View {
        HStack(spacing: 10) {
            Text(verbatim: field.definition.name)
                .appFont(.callout, weight: .medium, monospaced: true)
                .foregroundStyle(palette.chromeForeground.swiftUIColor)
                .frame(width: 150, alignment: .leading)

            switch field.definition.type {
            case .text:
                TextField("Value (leave empty if unset)", text: textValueBinding(at: index))
                    .textFieldStyle(.roundedBorder)
                    .appFont(.callout)
                    .accessibilityLabel("Value for \(field.definition.name)")
            case .date:
                Toggle("Set", isOn: includeBinding(at: index))
                    .appFont(.caption)
                    .accessibilityLabel("Include value for \(field.definition.name)")
                DatePicker(
                    "",
                    selection: dateValueBinding(at: index),
                    displayedComponents: [.date]
                )
                .labelsHidden()
                .disabled(!field.isIncluded)
                .accessibilityLabel("Date picker for \(field.definition.name)")
                Spacer(minLength: 0)
            case .datetime:
                Toggle("Set", isOn: includeBinding(at: index))
                    .appFont(.caption)
                    .accessibilityLabel("Include value for \(field.definition.name)")
                DatePicker(
                    "",
                    selection: dateValueBinding(at: index),
                    displayedComponents: [.date, .hourAndMinute]
                )
                .labelsHidden()
                .disabled(!field.isIncluded)
                .accessibilityLabel("Date and time picker for \(field.definition.name)")
                Stepper(
                    value: secondsBinding(at: index),
                    in: 0...59
                ) {
                    Text(verbatim: String(format: ":%02ds", Calendar.current.component(.second, from: field.dateValue)))
                        .appFont(.caption, monospaced: true)
                }
                .disabled(!field.isIncluded)
                .accessibilityLabel("Seconds for \(field.definition.name)")
                Spacer(minLength: 0)
            case .bool:
                Toggle("Set", isOn: includeBinding(at: index))
                    .appFont(.caption)
                    .accessibilityLabel("Include value for \(field.definition.name)")
                Toggle(field.boolValue ? "true" : "false", isOn: boolValueBinding(at: index))
                    .appFont(.callout, monospaced: true)
                    .disabled(!field.isIncluded)
                    .accessibilityLabel("Boolean value for \(field.definition.name)")
                Spacer(minLength: 0)
            }
        }
    }

    private var removeEmptyBinding: Binding<Bool> {
        Binding(
            get: { model.snippetController.insertPromptState?.removeEmptyVariables ?? false },
            set: { model.snippetController.insertPromptState?.removeEmptyVariables = $0 }
        )
    }

    private func includeBinding(at index: Int) -> Binding<Bool> {
        Binding(
            get: {
                guard let fields = model.snippetController.insertPromptState?.fields, index < fields.count else { return true }
                return fields[index].isIncluded
            },
            set: { newVal in
                guard model.snippetController.insertPromptState?.fields.indices.contains(index) == true else { return }
                model.snippetController.insertPromptState?.fields[index].isIncluded = newVal
            }
        )
    }

    private func textValueBinding(at index: Int) -> Binding<String> {
        Binding(
            get: {
                guard let fields = model.snippetController.insertPromptState?.fields, index < fields.count else { return "" }
                return fields[index].textValue
            },
            set: { newVal in
                guard model.snippetController.insertPromptState?.fields.indices.contains(index) == true else { return }
                model.snippetController.insertPromptState?.fields[index].textValue = newVal
            }
        )
    }

    private func dateValueBinding(at index: Int) -> Binding<Date> {
        Binding(
            get: {
                guard let fields = model.snippetController.insertPromptState?.fields, index < fields.count else { return Date() }
                return fields[index].dateValue
            },
            set: { newVal in
                guard model.snippetController.insertPromptState?.fields.indices.contains(index) == true else { return }
                model.snippetController.insertPromptState?.fields[index].dateValue = newVal
            }
        )
    }

    private func boolValueBinding(at index: Int) -> Binding<Bool> {
        Binding(
            get: {
                guard let fields = model.snippetController.insertPromptState?.fields, index < fields.count else { return false }
                return fields[index].boolValue
            },
            set: { newVal in
                guard model.snippetController.insertPromptState?.fields.indices.contains(index) == true else { return }
                model.snippetController.insertPromptState?.fields[index].boolValue = newVal
            }
        )
    }

    private func secondsBinding(at index: Int) -> Binding<Int> {
        Binding(
            get: {
                guard let fields = model.snippetController.insertPromptState?.fields, index < fields.count else { return 0 }
                return Calendar.current.component(.second, from: fields[index].dateValue)
            },
            set: { newSec in
                guard model.snippetController.insertPromptState?.fields.indices.contains(index) == true else { return }
                let current = model.snippetController.insertPromptState?.fields[index].dateValue ?? Date()
                if let updated = Calendar.current.date(bySetting: .second, value: min(max(0, newSec), 59), of: current) {
                    model.snippetController.insertPromptState?.fields[index].dateValue = updated
                }
            }
        )
    }
}

#endif
