@testable import RIBsChannel

extension ChannelScreen {
    /// 부모 없는 맨 위 화면으로 올린다. 활성화와 배치를 한 번에 한다.
    func mountAtRoot() {
        setActive(true)
        placeAtRoot()
    }
}
