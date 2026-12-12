//! The few libddcutil 2.x calls Lueur needs, transcribed from
//! /usr/include/ddcutil_c_api.h and ddcutil_types.h (libddcutil 3.0).

#![allow(dead_code)]

use std::ffi::{c_char, c_int, c_void, CStr};

pub type Status = c_int;
pub type DisplayRef = *mut c_void;
pub type DisplayHandle = *mut c_void;

pub const DDCA_SYSLOG_NEVER: c_int = 0;
pub const DDCA_INIT_OPTIONS_NONE: c_int = 0;

#[repr(C)]
#[derive(Clone, Copy)]
pub struct MccsVersion {
    pub major: u8,
    pub minor: u8,
}

#[repr(C)]
#[derive(Clone, Copy)]
pub struct IoPath {
    pub io_mode: c_int,
    /// Union of i2c_busno and hiddev_devno: both int.
    pub path: c_int,
}

/// DDCA_Display_Info, the element of DDCA_Display_Info_List.
#[repr(C)]
pub struct DisplayInfo {
    pub marker: [c_char; 4],
    pub dispno: c_int,
    pub path: IoPath,
    pub usb_bus: c_int,
    pub usb_device: c_int,
    pub mfg_id: [c_char; 4],
    pub model_name: [c_char; 14],
    pub sn: [c_char; 14],
    pub product_code: u16,
    pub edid_bytes: [u8; 128],
    pub vcp_version: MccsVersion,
    pub dref: DisplayRef,
}

/// DDCA_Display_Info2: DisplayInfo plus the DRM connector.
#[repr(C)]
pub struct DisplayInfo2 {
    pub marker: [c_char; 4],
    pub dispno: c_int,
    pub path: IoPath,
    pub usb_bus: c_int,
    pub usb_device: c_int,
    pub mfg_id: [c_char; 4],
    pub model_name: [c_char; 14],
    pub sn: [c_char; 14],
    pub product_code: u16,
    pub edid_bytes: [u8; 128],
    pub vcp_version: MccsVersion,
    pub dref: DisplayRef,
    pub drm_card_connector: [c_char; 32],
    pub drm_card_connector_found_by: c_int,
    pub drm_connector_id: i16,
    pub unused: [*mut c_void; 8],
}

#[repr(C)]
pub struct DisplayInfoList {
    pub ct: c_int,
    pub info: [DisplayInfo; 0],
}

#[repr(C)]
#[derive(Default, Clone, Copy)]
pub struct NonTableValue {
    pub mh: u8,
    pub ml: u8,
    pub sh: u8,
    pub sl: u8,
}

#[repr(C)]
pub struct CapVcp {
    pub marker: [c_char; 4],
    pub feature_code: u8,
    pub value_ct: c_int,
    pub values: *mut u8,
}

#[repr(C)]
pub struct Capabilities {
    pub marker: [c_char; 4],
    pub unparsed_string: *mut c_char,
    pub version_spec: MccsVersion,
    pub cmd_ct: c_int,
    pub cmd_codes: *mut u8,
    pub vcp_code_ct: c_int,
    pub vcp_codes: *mut CapVcp,
    pub msg_ct: c_int,
    pub messages: *mut *mut c_char,
}

#[link(name = "ddcutil")]
extern "C" {
    pub fn ddca_init2(libopts: *const c_char, syslog_level: c_int, opts: c_int, infomsg_loc: *mut *mut *mut c_char) -> Status;
    pub fn ddca_enable_verify(onoff: bool) -> bool;
    pub fn ddca_rc_name(status: Status) -> *const c_char;
    pub fn ddca_redetect_displays() -> Status;
    pub fn ddca_get_display_info_list2(include_invalid: bool, dlist_loc: *mut *mut DisplayInfoList) -> Status;
    pub fn ddca_free_display_info_list(dlist: *mut DisplayInfoList);
    pub fn ddca_get_display_info2(dref: DisplayRef, dinfo_loc: *mut *mut DisplayInfo2) -> Status;
    pub fn ddca_free_display_info2(info: *mut DisplayInfo2);
    pub fn ddca_open_display2(dref: DisplayRef, wait: bool, dh_loc: *mut DisplayHandle) -> Status;
    pub fn ddca_close_display(dh: DisplayHandle) -> Status;
    pub fn ddca_get_capabilities_string(dh: DisplayHandle, caps_loc: *mut *mut c_char) -> Status;
    pub fn ddca_parse_capabilities_string(caps: *const c_char, parsed_loc: *mut *mut Capabilities) -> Status;
    pub fn ddca_free_parsed_capabilities(parsed: *mut Capabilities);
    pub fn ddca_get_non_table_vcp_value(dh: DisplayHandle, code: u8, valrec: *mut NonTableValue) -> Status;
    pub fn ddca_set_non_table_vcp_value(dh: DisplayHandle, code: u8, hi: u8, lo: u8) -> Status;
}

pub fn rc_name(status: Status) -> String {
    // SAFETY: returns a static string, or null for an unknown code.
    let p = unsafe { ddca_rc_name(status) };
    if p.is_null() {
        return format!("error {status}");
    }
    unsafe { CStr::from_ptr(p) }.to_string_lossy().into_owned()
}

/// A fixed-size, NUL-padded char field as a trimmed String.
pub fn field(raw: &[c_char]) -> String {
    let bytes: Vec<u8> = raw.iter().take_while(|&&c| c != 0).map(|&c| c as u8).collect();
    String::from_utf8_lossy(&bytes).trim().to_string()
}
