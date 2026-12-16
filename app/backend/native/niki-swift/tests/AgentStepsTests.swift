import Foundation

// swiftc -parse-as-library tests/AgentStepsTests.swift AgentSteps.swift -o /tmp/agent-steps-tests && /tmp/agent-steps-tests
@main
struct AgentStepsTests {
    static func event(_ json: String) throws -> [String: Any] {
        try JSONSerialization.jsonObject(with: Data(json.utf8)) as! [String: Any]
    }

    static func main() throws {
        var steps = AgentSteps()
        precondition(steps.isEmpty)
        precondition(!steps.apply(try event(#"{"choices":[{"delta":{"content":"Hola"}}]}"#)))

        precondition(steps.apply(try event(#"{"niki_paso":{"estado":"empieza","etiqueta":"Corriendo un comando","detalle":"git status"}}"#)))
        precondition(steps.items.count == 1 && steps.items[0].state == .running)
        precondition(steps.items[0].line == "Corriendo un comando · git status")

        steps.apply(try event(#"{"niki_paso":{"estado":"termina","etiqueta":"Corriendo un comando","segundos":1.24}}"#))
        precondition(steps.items[0].state == .done)
        precondition(steps.items[0].line == "Corriendo un comando · git status (1.2 s)")

        // Un final sin comienzo se agrega ya cerrado.
        steps.apply(try event(#"{"niki_paso":{"estado":"termina","etiqueta":"Leyendo un archivo","error":true}}"#))
        precondition(steps.items.count == 2 && steps.items[1].state == .failed)
        precondition(steps.summary == "Hizo 2 pasos, 1 falló")

        let answer = "Listo.\n\n" + ExecStatus.verified
        precondition(ExecStatus.isVerified(answer))
        precondition(ExecStatus.visible(answer) == "Listo.")
        precondition(!ExecStatus.isVerified("Casi.\n\n" + ExecStatus.partial + ExecStatus.verified))
        print("Agent steps tests passed")
    }
}
