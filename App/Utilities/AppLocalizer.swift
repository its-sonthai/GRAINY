import Foundation
import GrainyCore

/// Lightweight reactive English / Vietnamese localizer driven by `AppSettings.language`.
/// Updates all SwiftUI views instantly when the user toggles language in Profile Settings.
public enum L10n {
    public static func t(_ en: String, vi: String, language: AppLanguage) -> String {
        switch language {
        case .english: en
        case .vietnamese: vi
        }
    }

    public static func tabTitle(_ tab: RootTab, language: AppLanguage) -> String {
        switch (tab, language) {
        case (.camera, .english): "CAMERA"
        case (.camera, .vietnamese): "MÁY ẢNH"
        case (.gallery, .english): "GALLERY"
        case (.gallery, .vietnamese): "THƯ VIỆN"
        case (.explore, .english): "EXPLORE"
        case (.explore, .vietnamese): "KHÁM PHÁ"
        case (.profile, .english): "PROFILE"
        case (.profile, .vietnamese): "HỒ SƠ"
        }
    }

    public static func galleryFilterTitle(_ filter: GalleryFilter, language: AppLanguage) -> String {
        switch (filter, language) {
        case (.all, .english): "ALL"
        case (.all, .vietnamese): "TẤT CẢ"
        case (.favorites, .english): "FAVORITES"
        case (.favorites, .vietnamese): "YÊU THÍCH"
        case (.albums, .english): "ALBUMS"
        case (.albums, .vietnamese): "ALBUM"
        case (.filmRolls, .english): "FILM ROLLS"
        case (.filmRolls, .vietnamese): "CUỘN PHIM"
        }
    }

    public static func paywallKicker(_ context: PaywallContext, language: AppLanguage) -> String {
        guard language == .vietnamese else { return context.editorialKicker }
        switch context {
        case .generalMembership: return "THÀNH VIÊN GRAINY PRO"
        case .lockedCamera: return "BỘ SƯU TẬP MÁY ẢNH"
        case .cameraLabRecipeLimit: return "KHO CÔNG THỨC BUỒNG TỐI"
        case .advancedFilmRoll: return "CUỘN PHIM NÂNG CAO"
        case .highResolutionExport: return "ĐỘ PHÂN GIẢI IN ẤN"
        }
    }

    public static func paywallHeadline(_ context: PaywallContext, language: AppLanguage) -> String {
        guard language == .vietnamese else { return context.editorialHeadline }
        switch context {
        case .generalMembership:
            return "Mỗi chiếc máy ảnh kể một câu chuyện riêng."
        case .lockedCamera(let cameraName, _):
            return "Chụp với \(cameraName) & trọn bộ sưu tập máy ảnh."
        case .cameraLabRecipeLimit:
            return "Xây dựng thư viện công thức phim không giới hạn."
        case .advancedFilmRoll:
            return "Lắp cuộn phim 24 & 36 tấm với chế độ Khóa Buồng Tối."
        case .highResolutionExport:
            return "Giữ trọn độ sắc nét 12MP–48MP & hạt phim nguyên bản."
        }
    }

    public static func paywallSubheadline(_ context: PaywallContext, language: AppLanguage) -> String {
        guard language == .vietnamese else { return context.editorialSubheadline }
        switch context {
        case .generalMembership:
            return "Mở khóa toàn bộ máy phim, máy CCD, ống kính thử nghiệm, công thức Camera Lab không giới hạn, cuộn phim 36 tấm và xuất ảnh Display P3 gốc."
        case .lockedCamera:
            return "Sở hữu lẻ từng gói máy ảnh hoặc mở khóa toàn bộ bộ sưu tập với GRAINY Pro."
        case .cameraLabRecipeLimit:
            return "Gói Miễn phí hỗ trợ tối đa \(SubscriptionState.freeTierCustomRecipeLimit) công thức tùy chỉnh. Nâng cấp để tạo và đồng bộ không giới hạn."
        case .advancedFilmRoll:
            return "Trải nghiệm cảm giác chụp phim thật: khóa kín cuộn phim ở chế độ Blind Mode cho tới tấm cuối cùng rồi tráng ra tờ ảnh contact sheet."
        case .highResolutionExport:
            return "Xuất ảnh đúng độ phân giải cảm biến gốc theo chuẩn màu Display P3 kèm đầy đủ thông số EXIF."
        }
    }
}
