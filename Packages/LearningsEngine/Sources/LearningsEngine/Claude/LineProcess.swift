import Foundation
import Synchronization

/// Runs a program and hands over its output line by line.
struct LineProcess: Sendable {
    struct End: Sendable {
        var code: Int32
        var errors: String
        var wasSilent = false
    }

    var executable: URL
    var arguments: [String]
    var environment: [String: String]
    var folder: URL
    /// A program that says nothing for this long is stopped.
    var silenceLimit: Duration = .seconds(1200)

    private struct State {
        var lastOutput = ContinuousClock.now
        var rest = Data()
        var errors = Data()
        var outputEnded = false
        var errorsEnded = false
        var code: Int32?
        var wasSilent = false
        var finish: CheckedContinuation<End, Never>?
    }

    /// `onLine` returns false to stop the program. Throws only when it can't be started.
    func run(input: Data, onLine: @escaping @Sendable (Data) -> Bool) async throws -> End {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.environment = environment
        process.currentDirectoryURL = folder
        let inPipe = Pipe(), outPipe = Pipe(), errorPipe = Pipe()
        process.standardInput = inPipe
        process.standardOutput = outPipe
        process.standardError = errorPipe

        let state = Mutex(State())
        let box = Box(process: process, state: state)
        outPipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            let lines = box.take(data)
            for line in lines where !onLine(line) {
                box.end()
                break
            }
            if data.isEmpty { handle.readabilityHandler = nil }
            box.finishIfDone()
        }
        errorPipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil }
            box.state.withLock { state in
                state.errors.append(data)
                if data.isEmpty { state.errorsEnded = true }
            }
            box.finishIfDone()
        }
        process.terminationHandler = { ended in
            box.state.withLock { $0.code = ended.terminationStatus }
            box.finishIfDone()
            // A child of the program may still hold a pipe open. Don't wait for it.
            DispatchQueue.global().asyncAfter(deadline: .now() + 1) {
                box.state.withLock { ($0.outputEnded, $0.errorsEnded) = (true, true) }
                box.finishIfDone()
            }
        }

        try process.run()

        let writer = inPipe.fileHandleForWriting
        _ = fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1)
        DispatchQueue.global().async {
            try? writer.write(contentsOf: input)
            try? writer.close()
        }
        let watchdog = Task {
            while true {
                try await Task.sleep(for: min(silenceLimit / 4, .seconds(15)))
                let isSilent = box.state.withLock { state in
                    guard state.code == nil, ContinuousClock.now - state.lastOutput > silenceLimit else { return false }
                    state.wasSilent = true
                    return true
                }
                if isSilent { box.end() }
            }
        }
        defer {
            watchdog.cancel()
            outPipe.fileHandleForReading.readabilityHandler = nil
            errorPipe.fileHandleForReading.readabilityHandler = nil
        }
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                box.state.withLock { $0.finish = continuation }
                box.finishIfDone()
            }
        } onCancel: {
            box.end()
        }
    }

    private final class Box: Sendable {
        let process: Process
        let state: Mutex<State>

        init(process: Process, state: consuming Mutex<State>) {
            self.process = process
            self.state = state
        }

        /// Adds output and returns the lines it completed. Empty data means the output ended.
        func take(_ data: Data) -> [Data] {
            state.withLock { state in
                state.lastOutput = .now
                if data.isEmpty {
                    state.outputEnded = true
                    defer { state.rest = Data() }
                    return state.rest.isEmpty ? [] : [state.rest]
                }
                state.rest.append(data)
                var lines = state.rest.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false)
                state.rest = Data(lines.removeLast())
                return lines.filter { !$0.isEmpty }.map { Data($0) }
            }
        }

        /// Asks the program to stop, and makes it stop if it hasn't after three seconds.
        func end() {
            guard process.isRunning else { return }
            process.terminate()
            DispatchQueue.global().asyncAfter(deadline: .now() + 3) { [process] in
                if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            }
        }

        func finishIfDone() {
            let done: (CheckedContinuation<End, Never>, End)? = state.withLock { state in
                guard let code = state.code, state.outputEnded, state.errorsEnded, let finish = state.finish else { return nil }
                state.finish = nil
                return (finish, End(code: code, errors: String(decoding: state.errors, as: UTF8.self), wasSilent: state.wasSilent))
            }
            if let (finish, end) = done { finish.resume(returning: end) }
        }
    }
}
