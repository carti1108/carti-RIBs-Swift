#if os(Android)
import Android
import AuthInfrastructure
import NetworkInfrastructure
import RIBsAndroid
import RIBsChannel
import TimeInfrastructure
import TodoInfrastructure
import TodoModularAndroid

// Kotlin `com.carti.ribs.samples.todomodular.core.SwiftBridge`(`:bridge` 모듈)와 짝을 이루는 손으로 쓴 JNI 표면(ADR-0010).
// 피처 화면의 상태와 입력, HTTP 요청·응답은 모두 앱 채널(`nativeChannelReceive`/`onChannelMessage`, ADR-0037, ADR-0043)로 오간다.
// 문자열은 모두 UTF-8 byte[]로 주고받는다. JNI의 NewStringUTF는 "수정된 UTF-8"이라 이모지 같은 보조 평면 문자가 깨진다.
// 모든 진입점은 Android 메인 스레드에서 불린다고 가정하고 `MainActor.assumeIsolated`로 확인한다.

public typealias Env = UnsafeMutablePointer<JNIEnv?>

private let bridgeClassName = "com/carti/ribs/samples/todomodular/core/SwiftBridge"

/// 메인 스레드 전용 상태. `MainActor`로 격리한다.
@MainActor private var renderTarget: RenderTarget?
nonisolated(unsafe) private var javaVM: UnsafeMutablePointer<JavaVM?>?

/// Kotlin `SwiftBridge.onRender(byte[])`를 부르는 데 필요한 전역 참조.
/// JNI 전역 참조와 메서드 ID는 스레드 사이에서 써도 되는 핸들이다.
private struct RenderTarget: @unchecked Sendable {
    let bridgeClass: jclass
    let onRender: jmethodID
    let onChannelMessage: jmethodID
}

@_cdecl("JNI_OnLoad")
public func JNI_OnLoad(vm: UnsafeMutablePointer<JavaVM?>, reserved: UnsafeMutableRawPointer?) -> jint {
    javaVM = vm
    return jint(JNI_VERSION_1_6)
}

@_cdecl("Java_com_carti_ribs_samples_todomodular_core_SwiftBridge_nativeAttachMainLooper")
public func nativeAttachMainLooper(env: Env, thiz: jobject) -> jboolean {
    MainActor.assumeIsolated { AndroidMainLooper.attach() } ? jboolean(JNI_TRUE) : jboolean(JNI_FALSE)
}

@_cdecl("Java_com_carti_ribs_samples_todomodular_core_SwiftBridge_nativeIsMainQueueDraining")
public func nativeIsMainQueueDraining(env: Env, thiz: jobject) -> jboolean {
    MainActor.assumeIsolated { AndroidMainLooper.isMainQueueDraining } ? jboolean(JNI_TRUE) : jboolean(JNI_FALSE)
}

@_cdecl("Java_com_carti_ribs_samples_todomodular_core_SwiftBridge_nativeStart")
/// `remoteTodos`가 참이면 할 일 저장소가 채널로 Kotlin의 HTTP 처리를 부른다(ADR-0033, ADR-0043). 거짓이면 앱 안의 샘플 서버를 쓴다.
public func nativeStart(env: Env, thiz: jobject, savedState: jbyteArray?, loginDelayMillis: jlong, remoteTodos: jboolean) -> jboolean {
    let saved = savedState.map { string(env, from: $0) }
    return start(env, savedState: saved) { clock, channel in
        TodoAppController(
            authRemoteDataSource: DelayedAuthRemoteDataSource(delay: .milliseconds(loginDelayMillis), clock: clock),
            todoRemoteDataSource: remoteTodos != 0 ? TodoRemoteDataSourceImpl(transport: httpTransport(channel)) : nil,
            clock: clock,
            channelScreens: AppChannelScreens.make(channel),
            sink: sendToKotlin
        )
    }
}

@MainActor
private func httpTransport(_ channel: Channel) -> any HTTPTransport {
    HTTPTransportChannelProxy { port, method, args in await channel.call(port: port, method: method, args: args) }
}

/// 피처 하나만 띄운다. `feature`는 `DemoFeature`의 원시값(UTF-8)이다.
@_cdecl("Java_com_carti_ribs_samples_todomodular_core_SwiftBridge_nativeStartDemo")
public func nativeStartDemo(env: Env, thiz: jobject, feature: jbyteArray, loginDelayMillis: jlong) -> jboolean {
    let name = string(env, from: feature)
    guard let demo = DemoFeature(rawValue: name) else { preconditionFailure("Unknown demo feature: \(name)") }
    return start(env, savedState: nil) { clock, channel in
        FeatureDemoController(
            feature: demo,
            authRemoteDataSource: DelayedAuthRemoteDataSource(delay: .milliseconds(loginDelayMillis), clock: clock),
            clock: clock,
            channelScreens: AppChannelScreens.make(channel),
            sink: sendToKotlin
        )
    }
}

private func start(
    _ env: Env,
    savedState: String?,
    makeController: @MainActor (any SleepClock, Channel) -> any RibController
) -> jboolean {
    let target = makeRenderTarget(env)
    let restored = MainActor.assumeIsolated { () -> Bool in
        precondition(controller == nil, "SwiftBridge.start called twice without stop")
        renderTarget = target
        let channel = Channel(host: KotlinChannelHost())
        appChannel = channel
        let app = makeController(TaskSleepClock(), channel)
        controller = app
        return app.start(savedState: savedState)
    }
    return restored ? jboolean(JNI_TRUE) : jboolean(JNI_FALSE)
}

@_cdecl("Java_com_carti_ribs_samples_todomodular_core_SwiftBridge_nativeHandleBackPress")
public func nativeHandleBackPress(env: Env, thiz: jobject) -> jboolean {
    MainActor.assumeIsolated { controller?.handleBackPress() ?? false } ? jboolean(JNI_TRUE) : jboolean(JNI_FALSE)
}

@_cdecl("Java_com_carti_ribs_samples_todomodular_core_SwiftBridge_nativeSaveState")
public func nativeSaveState(env: Env, thiz: jobject) -> jbyteArray? {
    let saved = MainActor.assumeIsolated { controller?.saveState() }
    return saved.flatMap { byteArray(env, from: $0) }
}

@_cdecl("Java_com_carti_ribs_samples_todomodular_core_SwiftBridge_nativeStop")
public func nativeStop(env: Env, thiz: jobject) {
    let target = MainActor.assumeIsolated { () -> RenderTarget? in
        controller?.stop()
        controller = nil
        appChannel = nil
        defer { renderTarget = nil }
        return renderTarget
    }
    if let target { env.pointee!.pointee.DeleteGlobalRef(env, target.bridgeClass) }
}

/// 앱 채널의 호스트 → 코어 메시지(ADR-0037). 멈춘 뒤 늦게 온 메시지는 버린다.
@_cdecl("Java_com_carti_ribs_samples_todomodular_core_SwiftBridge_nativeChannelReceive")
public func nativeChannelReceive(env: Env, thiz: jobject, message: jbyteArray) {
    let text = string(env, from: message)
    MainActor.assumeIsolated {
        guard let channel = appChannel else { return }
        do {
            try channel.receive(text)
        } catch {
            // 보내는 쪽은 이 앱의 Kotlin(AppChannel.kt)뿐이라 형식 오류는 계약 위반이다.
            preconditionFailure("RIBsChannel: \(error) — \(text)")
        }
    }
}

// MARK: - Kotlin 호출

private func makeRenderTarget(_ env: Env) -> RenderTarget {
    let jni = env.pointee!.pointee
    guard let localClass = jni.FindClass(env, bridgeClassName) else {
        preconditionFailure("JNI class not found: \(bridgeClassName)")
    }
    defer { jni.DeleteLocalRef(env, localClass) }
    guard let method = jni.GetStaticMethodID(env, localClass, "onRender", "([B)V"),
          let channelMethod = jni.GetStaticMethodID(env, localClass, "onChannelMessage", "([B)V"),
          let globalClass = jni.NewGlobalRef(env, localClass)
    else { preconditionFailure("JNI method not found on \(bridgeClassName)") }
    return RenderTarget(
        bridgeClass: globalClass,
        onRender: method,
        onChannelMessage: channelMethod
    )
}

/// 렌더러가 트리를 그릴 때마다 메인 스레드에서 불린다.
@MainActor
private func sendToKotlin(_ tree: String) {
    guard let target = renderTarget, let env = currentEnv() else { return }
    guard let bytes = byteArray(env, from: tree) else { return }
    defer { env.pointee!.pointee.DeleteLocalRef(env, bytes) }
    var argument = jvalue(l: bytes)
    env.pointee!.pointee.CallStaticVoidMethodA(env, target.bridgeClass, target.onRender, &argument)
    if env.pointee!.pointee.ExceptionCheck(env) == jboolean(JNI_TRUE) {
        // Kotlin 예외를 삼키지 않는다. 내용을 logcat에 남기고 앱을 멈춘다.
        env.pointee!.pointee.ExceptionDescribe(env)
        preconditionFailure("SwiftBridge.onRender threw")
    }
}

/// 앱 채널의 코어 → 호스트 끝. Kotlin `SwiftBridge.onChannelMessage(byte[])`를 부른다.
@MainActor
private final class KotlinChannelHost: ChannelHost {
    func send(_ message: String) {
        guard let target = renderTarget, let env = currentEnv() else { return }
        guard let bytes = byteArray(env, from: message) else { return }
        defer { env.pointee!.pointee.DeleteLocalRef(env, bytes) }
        var argument = jvalue(l: bytes)
        env.pointee!.pointee.CallStaticVoidMethodA(env, target.bridgeClass, target.onChannelMessage, &argument)
        if env.pointee!.pointee.ExceptionCheck(env) == jboolean(JNI_TRUE) {
            env.pointee!.pointee.ExceptionDescribe(env)
            preconditionFailure("SwiftBridge.onChannelMessage threw")
        }
    }
}

/// 메인 스레드는 Java 스레드라 이미 붙어 있다. 붙지 않은 스레드면 nil.
private func currentEnv() -> Env? {
    guard let vm = javaVM else { return nil }
    var raw: UnsafeMutableRawPointer?
    guard vm.pointee!.pointee.GetEnv(vm, &raw, jint(JNI_VERSION_1_6)) == JNI_OK, let raw else { return nil }
    return raw.assumingMemoryBound(to: JNIEnv?.self)
}

// MARK: - UTF-8 변환

private func string(_ env: Env, from array: jbyteArray) -> String {
    let jni = env.pointee!.pointee
    let count = Int(jni.GetArrayLength(env, array))
    var bytes = [UInt8](repeating: 0, count: count)
    bytes.withUnsafeMutableBufferPointer { buffer in
        buffer.baseAddress.map { jni.GetByteArrayRegion(env, array, 0, jsize(count), UnsafeMutableRawPointer($0).assumingMemoryBound(to: jbyte.self)) }
    }
    return String(decoding: bytes, as: UTF8.self)
}

private func byteArray(_ env: Env, from text: String) -> jbyteArray? {
    let jni = env.pointee!.pointee
    let bytes = Array(text.utf8)
    guard let array = jni.NewByteArray(env, jsize(bytes.count)) else { return nil }
    bytes.withUnsafeBufferPointer { buffer in
        buffer.baseAddress.map { jni.SetByteArrayRegion(env, array, 0, jsize(bytes.count), UnsafeRawPointer($0).assumingMemoryBound(to: jbyte.self)) }
    }
    return array
}
#endif
