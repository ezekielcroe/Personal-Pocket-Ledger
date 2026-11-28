//
//  AccountGroup.swift
//  Pocket Ledger
//
//  Enhanced with recursive nesting support
//

import Foundation

nonisolated struct AccountGroup: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    var name: String
    
    /// Unified container for both accounts and nested groups
    var memberIDs: [UUID]
    
    init(id: UUID = UUID(), name: String, memberIDs: [UUID] = []) {
        self.id = id
        self.name = name
        self.memberIDs = memberIDs
    }
}

// MARK: - Helper Functions

nonisolated extension AccountGroup {
    /// Safety limit on how deep group totals recurse.
    private static let maxRecursionDepth = 5
    
    /// How many levels of groups sit below this one (0 = contains no groups).
    /// This is the height of the subtree, not the distance from the top.
    /// A loop in stored data (possible after merging edits from two devices)
    /// is cut where it repeats, so this always finishes.
    func depth(in allGroups: [AccountGroup], visited: Set<UUID> = []) -> Int {
        let path = visited.union([id])
        var maxDepth = 0
        
        for memberID in memberIDs where !path.contains(memberID) {
            if let childGroup = allGroups.first(where: { $0.id == memberID }) {
                let childDepth = childGroup.depth(in: allGroups, visited: path)
                maxDepth = max(maxDepth, childDepth + 1)
            }
        }
        
        return maxDepth
    }
    
    /// True if no other group lists this one as a member.
    func isTopLevel(in allGroups: [AccountGroup]) -> Bool {
        !allGroups.contains { $0.id != id && $0.memberIDs.contains(id) }
    }
    
    /// Returns all UNIQUE account IDs contained in this group (recursive)
    /// Returns a Set to prevent double-counting
    func allAccountIDs(in allGroups: [AccountGroup],
                       accounts: [Account],
                       visited: Set<UUID> = [],
                       currentDepth: Int = 0) -> Set<UUID> {
        
        // SAFETY GUARD: Stop recursion if we hit the limit
        guard currentDepth < AccountGroup.maxRecursionDepth else {
            print("⚠️ Max group depth reached for \(name). Stopping recursion.")
            return []
        }
        
        var result: Set<UUID> = []
        
        // Cycle safety
        var newVisited = visited
        newVisited.insert(self.id)
        
        for memberID in memberIDs {
            // Check if it's an account
            if accounts.contains(where: { $0.id == memberID }) {
                result.insert(memberID)
            }
            // Check if it's a group (recurse)
            else if let childGroup = allGroups.first(where: { $0.id == memberID }) {
                // Only recurse if we haven't visited this group in this chain
                if !visited.contains(childGroup.id) {
                    // Pass incremented depth
                    result.formUnion(childGroup.allAccountIDs(in: allGroups,
                                                              accounts: accounts,
                                                              visited: newVisited,
                                                              currentDepth: currentDepth + 1))
                }
            }
        }
        
        return result
    }
    
    /// Checks if adding a member would create a cycle
    func wouldCreateCycle(byAdding candidateID: UUID,
                         in allGroups: [AccountGroup]) -> Bool {
        // If the candidate is this group itself, that's a cycle
        if candidateID == self.id {
            return true
        }
        
        // Check if the candidate is a group that contains this group (directly or indirectly)
        guard let candidateGroup = allGroups.first(where: { $0.id == candidateID }) else {
            return false  // Not a group, can't create cycle
        }
        
        return candidateGroup.containsGroup(self.id, in: allGroups)
    }
    
    /// Recursively checks if this group contains a specific group. Groups
    /// already visited are skipped, so a loop in stored data can't recurse forever.
    private func containsGroup(_ targetID: UUID, in allGroups: [AccountGroup], visited: Set<UUID> = []) -> Bool {
        if memberIDs.contains(targetID) {
            return true
        }
        let path = visited.union([id])
        for memberID in memberIDs where !path.contains(memberID) {
            if let childGroup = allGroups.first(where: { $0.id == memberID }),
               childGroup.containsGroup(targetID, in: allGroups, visited: path) {
                return true
            }
        }
        return false
    }
}
