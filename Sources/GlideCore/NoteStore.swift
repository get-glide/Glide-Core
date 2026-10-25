//
//  File.swift
//  GlideCore
//
//  Created by Aarnav on 6/25/26.
//

import Foundation

public enum NoteNameError: Error, Equatable {
    case empty
    case tooLong
    case invalidCharacters
    case alreadyExists
}

public struct NoteStore{
    public let directory: URL
    
    public init(directory: URL) {
        self.directory = directory
    }
    
    public func read(_ name: String) throws -> String{
        let url = try noteURL(name)
        return try String(contentsOf: url, encoding: .utf8)
    }
    
    public func write(_ contents: String, to name: String) throws {
        let url = try noteURL(name)
        try contents.write(to: url, atomically: true, encoding: .utf8)
    }
    
    public func delete(_ name: String) throws {
        let url = try noteURL(name)
        try FileManager.default.removeItem(at: url)
    }
    
    public func listNotes() throws -> [String] {
        let files = try FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil)
        return files
            .filter {$0.pathExtension == "md"}
            .map { $0.deletingPathExtension().lastPathComponent}
    }
    
    public func createDefaultNotesIfNeeded() throws {
        for note in DefaultNote.allCases{
            let url = directory.appendingPathComponent("\(note.rawValue).md")
            if !FileManager.default.fileExists(atPath: url.path){
                try write("", to: note.rawValue)
            }
        }
    }
    
    public static func makeDefault() throws -> NoteStore {
        let documents = try FileManager.default.url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let glideFolder = documents.appendingPathComponent("Glide", isDirectory: true)
        try FileManager.default.createDirectory(atPath: glideFolder.path, withIntermediateDirectories: true)
        return NoteStore(directory: glideFolder)
    }
    static func cleanedNewName(_ raw: String) throws -> String {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw NoteNameError.empty }
        guard name.count <= 100 else { throw NoteNameError.tooLong }
        
        let banned = CharacterSet(charactersIn: "/\\:").union(.controlCharacters)
        guard name.rangeOfCharacter(from: banned) == nil, !name.hasPrefix(".") else {
            throw NoteNameError.invalidCharacters
        }
        return name
    }
    
    private static func key(_ name: String) -> String {
        name.precomposedStringWithCanonicalMapping.lowercased()
    }
    
    public func createNote(named raw: String) throws -> String {
        let name = try Self.cleanedNewName(raw)
        let taken = Set(try listNotes().map(Self.key))
        guard !taken.contains(Self.key(name)) else { throw NoteNameError.alreadyExists }
        try write("", to: name)
        return name
    }
    
    func noteURL(_ name: String) throws -> URL {
        guard !name.isEmpty, !name.contains("/"), !name.contains("\0") else {
            throw NoteNameError.invalidCharacters
        }
        return directory.appendingPathComponent("\(name).md")
    }
    
    public func search(_ query: String) throws -> [SearchResult] {
        var results: [SearchResult] = []
        
        for name in try listNotes(){
            let contents = try read(name)
            let lines = contents.split(separator: "\n")
            
            for line in lines{
                if line.lowercased().contains(query.lowercased()){
                    results.append(SearchResult(noteName: name, line: String(line)))
                }
            }
        }
        return results
    }
    
    public func runDailyRollover() throws{
        let todayText = try read(DefaultNote.today.rawValue)
        let result = sweepCompletedTasks(from: todayText)
        
        try write(result.kept, to: DefaultNote.today.rawValue)
        
        if !result.archived.isEmpty{
            let existing = (try? read("Completed Tasks")) ?? ""
            let newLines = result.archived.joined(separator: "\n")
            let combined = existing.isEmpty ? newLines : existing + "\n" + newLines
            try write(combined, to: "Completed Tasks")
        }
    }
}
