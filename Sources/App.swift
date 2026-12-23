import SwiftUI
import HealthKit

@main
struct SaludMinApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}

struct ContentView: View {
    @State private var steps = "–"
    @State private var minutes = "–"
    @State private var status = "Sin consultar"
    private let store = HKHealthStore()

    var body: some View {
        List {
            Section("Hoy") {
                LabeledContent("Pasos", value: steps)
                LabeledContent("Minutos de ejercicio", value: minutes)
            }
            Section("Diagnóstico") {
                LabeledContent("HealthKit en el perfil", value: profileHasHealthKit)
                Text(status)
            }
            Button("Leer Salud") { Task { await load() } }
        }
    }

    // Revisa si el perfil con que se firmó la app incluye HealthKit.
    private var profileHasHealthKit: String {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let text = String(data: data, encoding: .isoLatin1) else { return "Sin perfil" }
        return text.contains("com.apple.developer.healthkit") ? "Sí" : "No"
    }

    private func load() async {
        guard HKHealthStore.isHealthDataAvailable() else {
            status = "Salud no disponible"
            return
        }
        let stepType = HKQuantityType(.stepCount)
        let exerciseType = HKQuantityType(.appleExerciseTime)
        do {
            try await store.requestAuthorization(toShare: [], read: [stepType, exerciseType])
            steps = try await todaySum(stepType, unit: .count())
            minutes = try await todaySum(exerciseType, unit: .minute())
            status = "Consulta correcta. Si no hay datos, revisa los permisos en Salud."
        } catch {
            status = "Error: \(error.localizedDescription)"
        }
    }

    private func todaySum(_ type: HKQuantityType, unit: HKUnit) async throws -> String {
        let start = Calendar.current.startOfDay(for: Date())
        let predicate = HKQuery.predicateForSamples(withStart: start, end: Date())
        let descriptor = HKStatisticsQueryDescriptor(
            predicate: .quantitySample(type: type, predicate: predicate),
            options: .cumulativeSum)
        do {
            let result = try await descriptor.result(for: store)
            guard let sum = result?.sumQuantity() else { return "Sin datos" }
            return String(Int(sum.doubleValue(for: unit)))
        } catch let error as HKError where error.code == .errorNoData {
            return "Sin datos"
        }
    }
}
