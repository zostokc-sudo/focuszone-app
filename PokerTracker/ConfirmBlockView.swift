import FamilyControls
import ManagedSettings
import SwiftUI

/// Dernière vérification avant un blocage qu'on ne pourra pas annuler.
/// Écran natif : seul iOS sait afficher le nom et l'icône des applications choisies.
struct ConfirmBlockView: View {
    let minutes: Int
    let language: String
    @State var selection: FamilyActivitySelection
    let onConfirm: (FamilyActivitySelection) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var picking = false

    private func tr(_ values: [String]) -> String {
        values[["en", "fr", "zh", "ru", "es", "pt"].firstIndex(of: language) ?? 0]
    }

    private var duration: String {
        minutes < 60 ? "\(minutes) min" : minutes % 60 == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(String(format: "%02d", minutes % 60))"
    }

    private var isEmpty: Bool {
        selection.applicationTokens.isEmpty && selection.categoryTokens.isEmpty && selection.webDomainTokens.isEmpty
    }

    private var question: String {
        [
            "Block these apps for \(duration)?",
            "Bloquer ces applications pendant \(duration) ?",
            "要屏蔽这些应用 \(duration) 吗？",
            "Заблокировать эти приложения на \(duration)?",
            "¿Bloquear estas apps durante \(duration)?",
            "Bloquear estes apps por \(duration)?"
        ][["en", "fr", "zh", "ru", "es", "pt"].firstIndex(of: language) ?? 0]
    }

    var body: some View {
        VStack(spacing: 14) {
            Text(question)
                .font(.title2.bold())
                .multilineTextAlignment(.center)
                .padding(.top, 28)
            Text(tr(["You won't be able to unblock them before the end.", "Tu ne pourras pas les débloquer avant la fin.", "结束前无法解除。", "Разблокировать до конца будет нельзя.", "No podrás desbloquearlas antes del final.", "Você não poderá desbloquear antes do fim."]))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            List {
                ForEach(Array(selection.applicationTokens), id: \.self) { Label($0) }
                ForEach(Array(selection.categoryTokens), id: \.self) { Label($0) }
                ForEach(Array(selection.webDomainTokens), id: \.self) { Label($0) }
            }
            .listStyle(.insetGrouped)
            Button(tr(["Change apps", "Modifier les applications", "更换应用", "Изменить приложения", "Cambiar apps", "Trocar apps"])) { picking = true }
            Button {
                onConfirm(selection)
                dismiss()
            } label: {
                Text(tr(["Yes, block", "Oui, bloquer", "确认屏蔽", "Да, заблокировать", "Sí, bloquear", "Sim, bloquear"]))
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color(red: 0.878, green: 0.157, blue: 0.227))
            .disabled(isEmpty)
            Button(tr(["Cancel", "Annuler", "取消", "Отмена", "Cancelar", "Cancelar"])) { dismiss() }
                .foregroundStyle(.secondary)
                .padding(.bottom, 12)
        }
        .padding(.horizontal, 20)
        .familyActivityPicker(isPresented: $picking, selection: $selection)
        .preferredColorScheme(.dark)
    }
}
