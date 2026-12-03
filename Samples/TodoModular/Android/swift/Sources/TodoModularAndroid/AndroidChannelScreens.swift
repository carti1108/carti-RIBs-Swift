import FeatureLoggedInAndroid
import FeatureLoggedOutAndroid
import FeatureTodoDetailAndroid
import FeatureTodoListAndroid

/// 피처별 앱 채널 화면(ADR-0037)을 만드는 함수 묶음. 코덱(bridge-gen 생성물)을 가진 브리지 층이 채운다.
@MainActor
public struct AndroidChannelScreens {
    public let loggedOut: LoggedOutAndroidViewFactory.ChannelScreenMaker
    public let loggedIn: LoggedInAndroidViewFactory.ChannelScreenMaker
    public let todoList: TodoListAndroidViewFactory.ChannelScreenMaker
    public let todoDetail: TodoDetailAndroidViewFactory.ChannelScreenMaker

    public init(
        loggedOut: @escaping LoggedOutAndroidViewFactory.ChannelScreenMaker,
        loggedIn: @escaping LoggedInAndroidViewFactory.ChannelScreenMaker,
        todoList: @escaping TodoListAndroidViewFactory.ChannelScreenMaker,
        todoDetail: @escaping TodoDetailAndroidViewFactory.ChannelScreenMaker
    ) {
        self.loggedOut = loggedOut
        self.loggedIn = loggedIn
        self.todoList = todoList
        self.todoDetail = todoDetail
    }
}
