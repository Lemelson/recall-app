import SwiftUI

public extension View {
    /// Inline-заголовок навбара. `navigationBarTitleDisplayMode` доступен только на iOS,
    /// поэтому спрятан за #if — модули при этом собираются и на macOS-хосте для тестов.
    func inlineNavTitle(_ title: String) -> some View {
        #if os(iOS)
        return self.navigationTitle(title).navigationBarTitleDisplayMode(.inline)
        #else
        return self.navigationTitle(title)
        #endif
    }

    func largeNavTitle(_ title: String) -> some View {
        #if os(iOS)
        return self.navigationTitle(title).navigationBarTitleDisplayMode(.large)
        #else
        return self.navigationTitle(title)
        #endif
    }

    /// Полноэкранная модалка на iOS; на macOS-хосте (тесты) падает на sheet.
    @ViewBuilder
    func recallFullScreenCover<Content: View>(
        isPresented: Binding<Bool>,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        #if os(iOS)
        self.fullScreenCover(isPresented: isPresented, onDismiss: onDismiss, content: content)
        #else
        self.sheet(isPresented: isPresented, onDismiss: onDismiss, content: content)
        #endif
    }
}
