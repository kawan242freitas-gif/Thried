use std::ffi::{c_char, CStr};
const MAX_MESSAGE_CHARS: usize = 4000;
fn valid_message(s: &str) -> bool {
    !s.trim().is_empty() && s.chars().count() <= MAX_MESSAGE_CHARS && !s.contains('\0')
}
/// # Safety
/// `text` must be null or point to a valid null-terminated UTF-8 C string.
#[no_mangle]
pub unsafe extern "C" fn pixel_validate_message(text: *const c_char) -> bool {
    if text.is_null() { return false; }
    CStr::from_ptr(text).to_str().map(valid_message).unwrap_or(false)
}
#[no_mangle]
pub extern "C" fn pixel_core_version() -> u32 { 1 }
// Scroll header settle points in logical iOS points: full search, filters, folded.
// The scroll view itself owns the interactive motion; this function only settles it.
#[no_mangle]
pub extern "C" fn pixel_header_snap(start: f64, proposed: f64, maximum: f64) -> f64 {
    let limit = if maximum.is_finite() { maximum.max(0.0) } else { 0.0 };
    let start = if start.is_finite() { start.clamp(0.0, limit) } else { 0.0 };
    let proposed = if proposed.is_finite() { proposed.clamp(0.0, limit) } else { start };
    // The regular list keeps its natural deceleration beyond the folding band.
    if proposed > 126.0 { return proposed; }
    let anchors = [0.0_f64, 54.0, 111.0];
    let nearest = anchors.iter().copied().min_by(|a,b| (a-proposed).abs().total_cmp(&(b-proposed).abs())).unwrap_or(0.0);
    let delta = proposed - start;
    let settled = if delta >= 10.0 && start < 109.0 {
        let next = anchors.iter().copied().find(|v| *v > start + 2.0).unwrap_or(111.0);
        nearest.max(next)
    } else if delta <= -10.0 && start <= 126.0 && start > 2.0 {
        let previous = anchors.iter().copied().rev().find(|v| *v < start - 2.0).unwrap_or(0.0);
        nearest.min(previous)
    } else { nearest };
    settled.clamp(0.0, limit)
}
#[cfg(test)]
mod tests {
    use super::*;
    use std::ffi::CString;
    #[test] fn unicode_and_limits() {
        assert!(valid_message("Oi, tudo bem? 😊"));
        assert!(!valid_message(" \n\t"));
        assert!(valid_message(&"é".repeat(4000)));
        assert!(!valid_message(&"a".repeat(4001)));
    }
    #[test] fn ffi() {
        let s = CString::new("Olá").unwrap();
        assert!(unsafe { pixel_validate_message(s.as_ptr()) });
        assert!(!unsafe { pixel_validate_message(std::ptr::null()) });
    }
    #[test] fn header_folds_on_short_upward_swipes() {
        assert_eq!(pixel_header_snap(0.0, 14.0, 190.0), 54.0);
        assert_eq!(pixel_header_snap(54.0, 66.0, 190.0), 111.0);
        assert_eq!(pixel_header_snap(0.0, 107.0, 190.0), 111.0);
    }
    #[test] fn header_reveals_in_reverse_and_resists_tiny_jitter() {
        assert_eq!(pixel_header_snap(111.0, 95.0, 190.0), 54.0);
        assert_eq!(pixel_header_snap(54.0, 39.0, 190.0), 0.0);
        assert_eq!(pixel_header_snap(54.0, 58.0, 190.0), 54.0);
        assert_eq!(pixel_header_snap(111.0, 109.0, 190.0), 111.0);
    }
    #[test] fn header_honors_scroll_bounds_and_list_inertia() {
        assert_eq!(pixel_header_snap(111.0, 175.0, 190.0), 175.0);
        assert_eq!(pixel_header_snap(190.0, 160.0, 220.0), 160.0);
        assert_eq!(pixel_header_snap(0.0, 14.0, 30.0), 30.0);
        assert_eq!(pixel_header_snap(0.0, f64::NAN, 0.0), 0.0);
    }
}
