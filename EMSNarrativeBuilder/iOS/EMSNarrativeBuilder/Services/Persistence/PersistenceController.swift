//
//  PersistenceController.swift
//  EMSNarrativeBuilder
//
//  Core Data stack with encryption support
//

import Foundation
import CoreData

class PersistenceController: ObservableObject {
    // MARK: - Singleton
    static let shared = PersistenceController()

    // MARK: - Preview (for SwiftUI previews)
    static var preview: PersistenceController = {
        let controller = PersistenceController(inMemory: true)

        // Create sample data for previews
        let viewContext = controller.container.viewContext

        let sampleRun = EMSRun(context: viewContext)
        sampleRun.id = UUID()
        sampleRun.createdAt = Date()
        sampleRun.updatedAt = Date()
        sampleRun.complaintType = ComplaintType.chestPain.rawValue
        sampleRun.status = RunStatus.completed.rawValue
        sampleRun.chiefComplaint = "Chest pain"
        sampleRun.narrativeText = "Sample narrative for preview"

        try? viewContext.save()
        return controller
    }()

    // MARK: - Container
    let container: NSPersistentContainer

    // MARK: - Context
    var viewContext: NSManagedObjectContext {
        return container.viewContext
    }

    // MARK: - Initialization
    init(inMemory: Bool = false) {
        container = NSPersistentContainer(name: "EMSNarrativeBuilder")

        if inMemory {
            container.persistentStoreDescriptions.first?.url = URL(fileURLWithPath: "/dev/null")
        } else {
            // Enable encryption (iOS Data Protection)
            let storeDescription = container.persistentStoreDescriptions.first
            storeDescription?.setOption(FileProtectionType.complete as NSObject,
                                       forKey: NSPersistentStoreFileProtectionKey)

            // Enable automatic migration
            storeDescription?.setOption(true as NSObject,
                                       forKey: NSMigratePersistentStoresAutomaticallyOption)
            storeDescription?.setOption(true as NSObject,
                                       forKey: NSInferMappingModelAutomaticallyOption)
        }

        container.loadPersistentStores { description, error in
            if let error = error {
                // In production, handle this error appropriately
                fatalError("Core Data failed to load: \(error.localizedDescription)")
            }
        }

        // Automatic merging of changes
        container.viewContext.automaticallyMergesChangesFromParent = true
        container.viewContext.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
    }

    // MARK: - Save Context
    func save() {
        let context = container.viewContext

        if context.hasChanges {
            do {
                try context.save()
            } catch {
                // In production, handle this error appropriately
                let nsError = error as NSError
                print("Core Data save error: \(nsError), \(nsError.userInfo)")
            }
        }
    }

    // MARK: - Background Context
    func newBackgroundContext() -> NSManagedObjectContext {
        let context = container.newBackgroundContext()
        context.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
        return context
    }

    // MARK: - Perform Background Task
    func performBackgroundTask(_ block: @escaping (NSManagedObjectContext) -> Void) {
        container.performBackgroundTask(block)
    }
}

// MARK: - Convenience Extensions
extension PersistenceController {
    // MARK: - Create Run
    func createRun(complaintType: ComplaintType, createdBy: String?) -> EMSRun {
        let run = EMSRun(context: viewContext)
        run.id = UUID()
        run.createdAt = Date()
        run.updatedAt = Date()
        run.complaintType = complaintType.rawValue
        run.status = RunStatus.draft.rawValue
        run.createdBy = createdBy
        run.isOfflineCreated = !NetworkMonitor.shared.isConnected
        run.needsSync = false
        run.narrativeVersion = 1

        // Create structured data
        let structuredData = StructuredData(context: viewContext)
        structuredData.id = UUID()
        structuredData.run = run
        run.structuredData = structuredData

        // Set auto-delete date (default 30 days)
        let autoDeleteDays = UserDefaults.standard.integer(forKey: "autoDeleteDays")
        if autoDeleteDays > 0 {
            run.autoDeleteAt = Calendar.current.date(byAdding: .day, value: autoDeleteDays, to: Date())
        }

        save()

        // Create audit log
        createAuditLog(run: run, action: "created", userId: createdBy)

        return run
    }

    // MARK: - Delete Run
    func deleteRun(_ run: EMSRun, deletedBy: String?) {
        createAuditLog(run: run, action: "deleted", userId: deletedBy)

        // Delete audio file if exists
        if let audioURL = run.audioFileURL,
           let url = URL(string: audioURL) {
            try? FileManager.default.removeItem(at: url)
        }

        viewContext.delete(run)
        save()
    }

    // MARK: - Create Audit Log
    func createAuditLog(run: EMSRun, action: String, userId: String?, details: String? = nil) {
        let log = AuditLog(context: viewContext)
        log.id = UUID()
        log.run = run
        log.timestamp = Date()
        log.action = action
        log.userId = userId
        log.details = details

        save()
    }

    // MARK: - Fetch Runs
    func fetchRuns(status: RunStatus? = nil, limit: Int? = nil) -> [EMSRun] {
        let request = NSFetchRequest<EMSRun>(entityName: "EMSRun")
        request.sortDescriptors = [NSSortDescriptor(keyPath: \EMSRun.createdAt, ascending: false)]

        if let status = status {
            request.predicate = NSPredicate(format: "status == %@", status.rawValue)
        }

        if let limit = limit {
            request.fetchLimit = limit
        }

        do {
            return try viewContext.fetch(request)
        } catch {
            print("Fetch runs error: \(error)")
            return []
        }
    }

    // MARK: - Fetch Sync Queue Items
    func fetchPendingSyncItems() -> [SyncQueueItem] {
        let request = NSFetchRequest<SyncQueueItem>(entityName: "SyncQueueItem")
        request.sortDescriptors = [NSSortDescriptor(keyPath: \SyncQueueItem.createdAt, ascending: true)]
        request.predicate = NSPredicate(format: "status == %@ OR status == %@", "pending", "failed")

        do {
            return try viewContext.fetch(request)
        } catch {
            print("Fetch sync items error: \(error)")
            return []
        }
    }

    // MARK: - Auto-Delete Expired Runs
    func deleteExpiredRuns() {
        let request = NSFetchRequest<EMSRun>(entityName: "EMSRun")
        request.predicate = NSPredicate(format: "autoDeleteAt != nil AND autoDeleteAt < %@", Date() as NSDate)

        do {
            let expiredRuns = try viewContext.fetch(request)
            for run in expiredRuns {
                deleteRun(run, deletedBy: "system")
            }
            print("Deleted \(expiredRuns.count) expired runs")
        } catch {
            print("Delete expired runs error: \(error)")
        }
    }

    // MARK: - Delete Old Audio Files
    func deleteOldAudioFiles() {
        let request = NSFetchRequest<EMSRun>(entityName: "EMSRun")
        request.predicate = NSPredicate(format: "audioDeleteAt != nil AND audioDeleteAt < %@", Date() as NSDate)

        do {
            let runs = try viewContext.fetch(request)
            for run in runs {
                if let audioURL = run.audioFileURL,
                   let url = URL(string: audioURL) {
                    try? FileManager.default.removeItem(at: url)
                    run.audioFileURL = nil
                    run.audioDeleteAt = nil
                }
            }
            save()
            print("Deleted audio files for \(runs.count) runs")
        } catch {
            print("Delete old audio files error: \(error)")
        }
    }
}

// MARK: - Network Monitor (Simple)
class NetworkMonitor: ObservableObject {
    static let shared = NetworkMonitor()

    @Published var isConnected: Bool = true

    private init() {
        // In production, use NWPathMonitor from Network framework
        // This is a simplified version
    }
}

// MARK: - Core Data Model Definition (Text representation)
/*

 To create the actual .xcdatamodeld file in Xcode:

 1. File > New > File > Core Data > Data Model
 2. Name: EMSNarrativeBuilder.xcdatamodeld
 3. Add the following entities:

 Entity: EMSRun
 - id: UUID
 - incidentNumber: String (optional)
 - createdAt: Date
 - updatedAt: Date
 - complaintType: String
 - templateId: String (optional)
 - status: String
 - isOfflineCreated: Boolean
 - needsSync: Boolean
 - audioFileURL: String (optional)
 - audioRecordedAt: Date (optional)
 - audioDuration: Double
 - audioDeleteAt: Date (optional)
 - transcriptText: String (optional)
 - transcriptionMode: String (optional)
 - transcriptionConfidence: Double
 - transcribedAt: Date (optional)
 - narrativeText: String (optional)
 - narrativeStyle: String (optional)
 - narrativeLength: String (optional)
 - narrativeGeneratedAt: Date (optional)
 - narrativeVersion: Integer 32
 - qualityWarnings: Binary Data (optional)
 - lastQualityCheck: Date (optional)
 - createdBy: String (optional)
 - lastEditedBy: String (optional)
 - autoDeleteAt: Date (optional)
 - isArchived: Boolean
 - Relationship: structuredData (to StructuredData, one-to-one)
 - Relationship: auditLogs (to AuditLog, one-to-many)

 Entity: StructuredData
 - id: UUID
 - dispatchComplaint: String (optional)
 - sceneDescription: String (optional)
 - patientFoundPosition: String (optional)
 - sceneAddress: String (optional)
 - patientAge: String (optional)
 - patientSex: String (optional)
 - patientName: String (optional)
 - patientDOB: Date (optional)
 - onset: String (optional)
 - provocation: String (optional)
 - quality: String (optional)
 - radiation: String (optional)
 - severity: String (optional)
 - time: String (optional)
 - symptoms: String (optional)
 - allergies: String (optional)
 - medications: String (optional)
 - pastMedicalHistory: String (optional)
 - lastOralIntake: String (optional)
 - events: String (optional)
 - chiefComplaint: String (optional)
 - primaryAssessment: String (optional)
 - secondaryAssessment: String (optional)
 - pertinentNegatives: String (optional)
 - transportMode: String (optional)
 - transportDestination: String (optional)
 - transportReason: String (optional)
 - transferOfCare: String (optional)
 - isRefusal: Boolean
 - refusalCapacityAssessment: String (optional)
 - refusalRisksExplained: String (optional)
 - refusalAdvisedToCall911: Boolean
 - refusalSignature: String (optional)
 - refusalWitness: String (optional)
 - Relationship: run (to EMSRun, one-to-one, inverse: structuredData)
 - Relationship: vitalSets (to VitalSet, one-to-many)
 - Relationship: interventions (to Intervention, one-to-many)

 Entity: VitalSet
 - id: UUID
 - timestamp: Date (optional)
 - timeRecorded: String (optional)
 - systolicBP: Integer 16
 - diastolicBP: Integer 16
 - heartRate: Integer 16
 - respiratoryRate: Integer 16
 - oxygenSaturation: Integer 16
 - temperature: Double
 - temperatureUnit: String (optional)
 - bloodGlucose: Integer 16
 - painScore: Integer 16
 - gcs: Integer 16
 - pupils: String (optional)
 - notes: String (optional)
 - wasProvided: Boolean
 - Relationship: structuredData (to StructuredData, many-to-one)

 Entity: Intervention
 - id: UUID
 - timestamp: Date (optional)
 - timePerformed: String (optional)
 - type: String
 - description: String
 - details: String (optional)
 - medicationName: String (optional)
 - dose: String (optional)
 - route: String (optional)
 - wasProvided: Boolean
 - response: String (optional)
 - responseTimestamp: Date (optional)
 - Relationship: structuredData (to StructuredData, many-to-one)

 Entity: AuditLog
 - id: UUID
 - timestamp: Date
 - action: String
 - userId: String (optional)
 - details: String (optional)
 - ipAddress: String (optional)
 - Relationship: run (to EMSRun, many-to-one, inverse: auditLogs)

 Entity: SyncQueueItem
 - id: UUID
 - runId: UUID
 - operation: String
 - payload: Binary Data
 - createdAt: Date
 - attempts: Integer 16
 - lastAttemptAt: Date (optional)
 - error: String (optional)
 - status: String

 */
