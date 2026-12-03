#if canImport(FoundationEssentials)
import FoundationEssentials
#else
import Foundation
#endif
import RIBsChannel

// bridge-gen이 지원하는 경계 타입을 모두 담은 계약. 생성물은 `Tests/BridgeGenRoundTripTests/Generated`와
// `Tests/BridgeGenFixtures/Snapshots`에 있고, `BridgeGenTests`가 생성기 출력과 같은지 확인한다.

public enum Priority: Int, Equatable, Sendable {
    case low
    case normal = 5
    case high
}

public enum Channel: String, Equatable, Sendable {
    case email
    case push = "push_notification"
}

public enum Mood: Equatable, Sendable {
    case calm
    case busy
}

public struct Tag: Equatable, Sendable {
    public var name: String
    public var color: UInt8

    public init(name: String, color: UInt8) {
        self.name = name
        self.color = color
    }
}

public enum Badge: Equatable, Sendable {
    case none
    case count(Int32)
    case label(text: String, until: Date?)
}

/// 제네릭은 타입 인자 조합 하나로만 쓴다. 생성물 이름은 `Page`다(ADR-0040).
public struct Page<Item: Equatable & Sendable>: Equatable, Sendable {
    public var items: [Item]
    public var nextCursor: String?

    public init(items: [Item], nextCursor: String?) {
        self.items = items
        self.nextCursor = nextCursor
    }
}

/// 자기 자신을 연관값으로 가리키는 재귀 enum.
public indirect enum Expr: Equatable, Sendable {
    case number(Int32)
    case sum([Expr])
    case negate(Expr)
}

/// 자기 자신을 배열 필드로 가리키는 재귀 struct.
public struct Folder: Equatable, Sendable {
    public var name: String
    public var children: [Folder]

    public init(name: String, children: [Folder]) {
        self.name = name
        self.children = children
    }
}

/// 셸 기능의 선언한 오류 타입. 결과 안에서는 연관값이 없는 case도 `{"kind": …}` 객체다.
public enum FetchError: Equatable, Sendable {
    case denied
    case notFound(path: String)
}

/// 값을 돌려주는 셸 기능 결과(ADR-0040 결정 6)와 같은 모양.
public enum FetchResult: Equatable, Sendable {
    case success(value: Tag)
    case failure(error: FetchError)
    case transport(message: String)
}

/// `Void`를 돌려주는 셸 기능 결과와 같은 모양. `success`에 `value`가 없다.
public enum SaveResult: Equatable, Sendable {
    case success
    case failure(error: FetchError)
    case transport(message: String)
}

public struct SampleViewState: Equatable, Sendable {
    public var tiny: Int8
    public var small: Int16
    public var medium: Int32
    public var big: Int64
    public var plain: Int
    public var ubyte: UInt8
    public var ushort: UInt16
    public var uint: UInt32
    public var ratio: Float
    public var score: Double
    public var flag: Bool
    public var title: String
    public var createdAt: Date
    public var link: URL
    public var id: UUID
    public var blob: Data
    public var tags: [Tag]
    public var labels: Set<String>
    public var counts: [String: Int]
    public var nested: [String: [Tag?]]
    public var optionalLink: URL?
    public var priority: Priority
    public var channel: Channel
    public var mood: Mood
    public var badge: Badge
    public var history: [Badge]
    public var huge: UInt64
    public var amount: Decimal
    /// String raw 값 enum 키: raw 값을 키로 한 객체.
    public var byChannel: [Channel: Int]
    /// Int raw 값 enum 키: `[{key, value}]` 배열.
    public var byPriority: [Priority: String]
    /// 문자열이 아닌 키: `[{key, value}]` 배열.
    public var byId: [Int64: Tag]

    public init(
        tiny: Int8, small: Int16, medium: Int32, big: Int64, plain: Int,
        ubyte: UInt8, ushort: UInt16, uint: UInt32, ratio: Float, score: Double,
        flag: Bool, title: String, createdAt: Date, link: URL, id: UUID, blob: Data,
        tags: [Tag], labels: Set<String>, counts: [String: Int], nested: [String: [Tag?]],
        optionalLink: URL?, priority: Priority, channel: Channel, mood: Mood, badge: Badge, history: [Badge],
        huge: UInt64, amount: Decimal, byChannel: [Channel: Int], byPriority: [Priority: String], byId: [Int64: Tag]
    ) {
        self.tiny = tiny
        self.small = small
        self.medium = medium
        self.big = big
        self.plain = plain
        self.ubyte = ubyte
        self.ushort = ushort
        self.uint = uint
        self.ratio = ratio
        self.score = score
        self.flag = flag
        self.title = title
        self.createdAt = createdAt
        self.link = link
        self.id = id
        self.blob = blob
        self.tags = tags
        self.labels = labels
        self.counts = counts
        self.nested = nested
        self.optionalLink = optionalLink
        self.priority = priority
        self.channel = channel
        self.mood = mood
        self.badge = badge
        self.history = history
        self.huge = huge
        self.amount = amount
        self.byChannel = byChannel
        self.byPriority = byPriority
        self.byId = byId
    }
}

public enum SampleViewAction: Equatable, Sendable {
    case refresh
    case pick(id: UUID, at: Date)
    case setPriority(Priority)
    case setChannel(Channel)
    case update(tags: [Tag], counts: [String: Int]?)
    case upload(Data)
    case open(URL)
    case mark(Badge, labels: Set<String>)
    case resize(width: UInt16, height: Int8, scale: Float)
    case transfer(amount: Decimal, to: Int64)
    /// Swift `Int`는 wire에서 `int32`다(ADR-0040).
    case seek(offset: Int)
    case loadPage(Page<Tag>)
    case evaluate(Expr)
    case browse(Folder)
    case fetched(FetchResult)
    case saved(SaveResult)
}

/// 화면 계약이 닿지 않으므로 생성 대상이 아니다. 지원하지 않는 필드가 있어도 생성이 성공해야 한다.
public struct SampleClock: Sendable {
    public let now: @Sendable () -> Date
}

/// 자식 화면 슬롯(#46). String raw 값이 있으면 그 값이 wire 이름이다.
public enum SampleSlot: String, CaseIterable, Sendable {
    case main
    case side = "aside"
}

/// 셸 기능 오류. 셸이 보내면 연관값이 없어도 `{"kind": …}` 객체다(ADR-0043).
public enum SampleShellError: ShellCallError, Equatable, Sendable {
    case denied
    case offline(reason: String)
    case cancelled

    public static func transport(_ message: String) -> SampleShellError {
        .offline(reason: message)
    }
}

/// 셸 기능. bridge-gen이 채널 프록시와 TS·Kotlin 셸 처리 인터페이스를 만든다(#45).
@MainActor
public protocol SampleStorage: ShellProvided {
    func load(key: String) async throws(SampleShellError) -> Tag?
    func save(_ tag: Tag, under key: String) async throws(SampleShellError)
    func count() async throws(SampleShellError) -> Int64
}
