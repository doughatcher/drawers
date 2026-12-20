import SwiftUI
@preconcurrency import HomeKit

enum Bolt: Int {
    case open=0, locked=1, jammed=2, unknown=3
    var label:String {
        switch self {
        case .locked: "Locked"
        case .open: "Unlocked"
        case .jammed: "Jammed"
        case .unknown: "Unavailable"
        }
    }
}

struct DoorReview: Identifiable {
    let id=UUID()
    let accessory:UUID
    let initial:Bolt
    let expires=Date().addingTimeInterval(30)
    var lock:Bool { initial == .open }
    var verb:String { lock ? "Lock" : "Unlock" }
}

@MainActor
final class EntranceModel:NSObject,ObservableObject, @preconcurrency HMHomeManagerDelegate {
    @Published var state:Bolt = .unknown
    @Published var detail="Connecting to Apple Home…"
    @Published var writing=false
    @Published var review:DoorReview?
    private var manager:HMHomeManager?
    private var active=false
    private var reading=false
    private var sequence=0
    private var lastID:UUID?
    private let fixture:Bool
    init(fixture:Bool) { self.fixture=fixture }

    // Resolve by exact accessory, location and home. Never pick the first available lock.
    private var binding:(UUID,HMCharacteristic,HMCharacteristic)? {
        guard let manager,manager.authorizationStatus.contains(.authorized) else {return nil}
        let candidates=manager.homes.filter{$0.name=="My Home"}.flatMap(\.accessories).filter{
            $0.room?.name=="Entrance" && $0.name=="SwitchBot Lock Vision"
        }
        guard candidates.count==1,let lock=candidates.first,lock.isReachable,
              let service=lock.services.first(where:{$0.serviceType==HMServiceTypeLockMechanism}),
              let current=service.characteristics.first(where:{$0.characteristicType==HMCharacteristicTypeCurrentLockMechanismState}),
              let target=service.characteristics.first(where:{$0.characteristicType==HMCharacteristicTypeTargetLockMechanismState}),
              target.properties.contains(HMCharacteristicPropertyWritable) else {return nil}
        return (lock.uniqueIdentifier,current,target)
    }

    func observe() async {
        active=true
        if fixture {
            state = .locked
            detail="Preview only"
            lastID=UUID()
            return
        }
        if manager==nil {
            let home=HMHomeManager()
            manager=home
            home.delegate=self
        }
        while !Task.isCancelled && active {
            if !writing && review==nil {await check()}
            do {try await Task.sleep(for:.seconds(12))}catch{return}
        }
    }

    func pause() {
        active=false
        sequence+=1
        review=nil
        state = .unknown
        lastID=nil
        reading=false
    }

    func homeManagerDidUpdateHomes(_ manager:HMHomeManager) {
        guard active,!writing else {return}
        review=nil
        Task {await check()}
    }
    func homeManager(_ manager:HMHomeManager,didUpdate status:HMHomeManagerAuthorizationStatus) {
        if !status.contains(.authorized) {
            review=nil
            state = .unknown
            lastID=nil
        }
        Task {await check()}
    }

    private func read(_ c:HMCharacteristic) async throws -> Bolt {
        try await c.readValue()
        guard let v=c.value as? NSNumber else {return .unknown}
        return Bolt(rawValue:v.intValue) ?? .unknown
    }
    func check() async {
        guard active,!fixture,!reading,!writing else {return}
        guard let (id,current,_)=binding else {
            state = .unknown
            lastID=nil
            let access=manager?.authorizationStatus
            detail=access?.contains(.authorized)==true ? "Waiting for SwitchBot Lock Vision in Entrance." :
                "Allow access to Apple Home on this device."
            return
        }
        let generation=sequence
        reading=true
        let sample=(try? await read(current)) ?? .unknown
        guard active,sequence==generation else {return}
        reading=false
        guard binding?.0==id else {state = .unknown;lastID=nil;return}
        state=sample
        lastID=id
        detail=sample == .unknown ? "Couldn’t read the lock. Check Apple Home." : "SwitchBot Lock Vision"
    }

    func prepare() {
        guard active,!reading,!writing,let id=lastID,state == .locked || state == .open else {return}
        review=DoorReview(accessory:id,initial:state)
    }

    func confirm(_ request:DoorReview) async {
        guard active, !fixture, !writing, Date()<request.expires, request.initial==state,
              let (id,current,_)=binding, id==request.accessory else {
            detail="Review expired. Check the lock again."
            return
        }
        let generation=sequence
        writing=true
        defer {writing=false}
        detail="Checking the front door…"
        do {
            let actual=try await read(current)
            guard active,generation==sequence,Date()<request.expires,actual==request.initial,
                  let (same,_,target)=binding,same==id else {
                state = .unknown
                detail="The lock changed. Nothing was sent."
                return
            }
            detail=request.lock ? "Locking…" : "Unlocking…"
            let desired:Bolt=request.lock ? .locked : .open
            try await target.writeValue(NSNumber(value:desired.rawValue))
            for _ in 0..<5 {
                try await Task.sleep(for:.seconds(1))
                guard active,generation==sequence,binding?.0==id else {return}
                let reading=try await read(current)
                guard active,generation==sequence else {return}
                state=reading
                if state==desired {detail="Confirmed by Apple Home";return}
                if state == .jammed {break}
            }
            detail="Change unconfirmed. Check the door."
        } catch {
            state = .unknown
            detail="Apple Home couldn’t confirm the change. Check the door."
        }
    }
}
