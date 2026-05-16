const std = @import("std");

const VERSION = "3.4.5";

pub fn build(b: *std.Build) void {
	const upstream = b.dependency("ffi", .{});
	const target   = b.standardTargetOptions(.{});
	const optimize = b.standardOptimizeOption(.{});
	
    const linkage = b.option(std.builtin.LinkMode, "linkage", "Link mode") orelse .static;

	// configure options
	const enable_debug              = b.option(bool, "enable-debug", "")              orelse false;
	const disable_exec_static_tramp = b.option(bool, "disable-exec-static-tramp", "") orelse false;
	const enable_pax_emutramp       = b.option(bool, "enable-pax-emutramp", "")       orelse false;
	const disable_raw_api           = b.option(bool, "disable-raw-api", "")           orelse false;
	const disable_structs           = b.option(bool, "disable-structs", "")           orelse false;
	const enable_purify_safety      = b.option(bool, "enable-purify-safety", "")      orelse false;
	
	const arch = target.result.cpu.arch;
	const os   = target.result.os.tag;
	const abi  = target.result.abi;
	
	const sizeof_double      = target.result.cTypeByteSize(.double);
	const sizeof_long_double = target.result.cTypeByteSize(.longdouble);
	
	const ffi_exec_trampoline_table = (arch == .arm or arch == .aarch64) and os == .macos;
	const have_long_double = sizeof_double != sizeof_long_double;

	const fficonfig_h_defs = b.addConfigHeader(.{
		.include_path = "fficonfig.h.defs",
	}, .{
			.AC_APPLE_UNIVERSAL_BUILD = null,
			.EH_FRAME_FLAGS = "a",
			.FFI_DEBUG = if (enable_debug) true else null,
			.FFI_EXEC_STATIC_TRAMP = if (os == .linux and !disable_exec_static_tramp) true else null,
			.FFI_EXEC_TRAMPOLINE_TABLE = if (ffi_exec_trampoline_table) true else null,
			.FFI_MMAP_EXEC_EMUTRAMP_PAX = if (enable_pax_emutramp) true else null,
			.FFI_MMAP_EXEC_WRIT = switch (os) {
				.macos, .freebsd, .openbsd, .solaris => true,
				.linux => if (abi == .android) true else null,
				else => null,
			},
			.FFI_NO_RAW_API = if (disable_raw_api) true else null,
			.FFI_NO_STRUCTS = if (disable_structs) true else null,
			.HAVE_ALLOCA_H = if (os == .linux) true else null,
			.HAVE_AS_CFI_PSEUDO_OP = true,
			.HAVE_AS_REGISTER_PSEUDO_OP = null,
			.HAVE_AS_S390_ZARCH = null,
			.HAVE_AS_SPARC_UA_PCREL = null,
			.HAVE_AS_X86_64_UNWIND_SECTION_TYPE = true,
			.HAVE_AS_X86_PCREL = true,
			.HAVE_DLFCN_H = if (os != .windows) true else null,
			.HAVE_HIDDEN_VISIBILITY_ATTRIBUTE = if (os != .windows) true else null,
			.HAVE_INTTYPES_H = true,
			.HAVE_LONG_DOUBLE = if (have_long_double) true else null,
			.HAVE_LONG_DOUBLE_VARIANT = if (arch == .powerpc and (os == .freebsd or os == .openbsd or os == .netbsd)) true else null,
			.HAVE_MEMCPY = true,
			.HAVE_MEMFD_CREATE = if (os == .linux) true else null,
			.HAVE_PTRAUTH = null,  // maybe macos, arm ?
			.HAVE_RO_EH_FRAME = true,
			.HAVE_STDINT_H = true,
			.HAVE_STDIO_H = true,
			.HAVE_STDLIB_H = true,
			.HAVE_STRINGS_H = true,
			.HAVE_STRING_H = true,
			.HAVE_SYS_MEMFD_H = null,
			.HAVE_SYS_STAT_H = true,
			.HAVE_SYS_TYPES_H = true,
			.HAVE_UNISTD_H = true,
			.LIBFFI_GNU_SYMBOL_VERSIONING = true,
			.LT_OBJDIR = ".libs/",
			.PACKAGE = "libffi",
			.PACKAGE_BUGREPORT = "http://github.com/libffi/libffi/issues",
			.PACKAGE_NAME = "libffi",
			.PACKAGE_STRING = "libffi " ++ VERSION,
			.PACKAGE_TARNAME = "libffi",
			.PACKAGE_URL = "",
			.PACKAGE_VERSION = VERSION,
			.SIZEOF_DOUBLE = sizeof_double,
			.SIZEOF_LONG_DOUBLE = sizeof_long_double,
			.SIZEOF_SIZE_T = target.result.ptrBitWidth() / 8,
			.STDC_HEADERS = true,
			.SYMBOL_UNDERSCORE = null,  // maybe macos, win32 ?
			.USING_PURIFY = if (enable_purify_safety) true else null,
			.VERSION = VERSION,
	});
	
	const fficonfig_h = b.addWriteFiles();
	_ = fficonfig_h.add("fficonfig.h",
		\\#include <fficonfig.h.defs>
		\\
		\\/* Define WORDS_BIGENDIAN to 1 if your processor stores words with the most
		\\   significant byte first (like Motorola and SPARC, unlike Intel). */
		\\#if defined AC_APPLE_UNIVERSAL_BUILD
		\\# if defined __BIG_ENDIAN__
		\\#  define WORDS_BIGENDIAN 1
		\\# endif
		\\#else
		\\# ifndef WORDS_BIGENDIAN
		\\/* #  undef WORDS_BIGENDIAN */
		\\# endif
		\\#endif
		\\
		\\
		\\#ifdef HAVE_HIDDEN_VISIBILITY_ATTRIBUTE
		\\#ifdef LIBFFI_ASM
		\\#ifdef __APPLE__
		\\#define FFI_HIDDEN(name) .private_extern name
		\\#else
		\\#define FFI_HIDDEN(name) .hidden name
		\\#endif
		\\#else
		\\#define FFI_HIDDEN __attribute__ ((visibility ("hidden")))
		\\#endif
		\\#else
		\\#ifdef LIBFFI_ASM
		\\#define FFI_HIDDEN(name)
		\\#else
		\\#define FFI_HIDDEN
		\\#endif
		\\#endif
	);
	
	const ffi_h = b.addConfigHeader(.{
		.style = .{ .autoconf_at = upstream.path("include/ffi.h.in") },
		.include_path = "ffi.h",
	}, .{
		.FFI_EXEC_TRAMPOLINE_TABLE = ffi_exec_trampoline_table,
		.HAVE_LONG_DOUBLE = have_long_double,
		.TARGET = switch (arch) {
			.aarch64 => switch (os) { .windows => "ARM_WIN64", else => "AARCH64" },
			//.alpha => "ALPHA",
			.arc => "ARC",
			.arm => switch (os) { .windows => "ARM_WIN32", else => "ARM" },
			//.avr32 => "AVR32",
			//.bfin => "BFIN",
			//.cris => "LIBFFI_CRIS",
			//.csky => "CSKY",
			//.frv => "FRV",
			//.hppa => ...
			//.ia64 => "IA64",
			//.kvx => "KVX",
			.loongarch64 => "LOONGARCH64",
			//.m32r => "M32R",
			//.m68k => "M68K",
			//.m88k => "M88K",
			//.microblaze => "MICROBLAZE",
			//.moxie => "MOXIE",
			//.metag => "METAG",
			.mips => "MIPS",
			//.nios2 => "NIOS2",
			//.or1k => "OR1K",
			.powerpc => switch (os) {
				.aix => "POWERPC_AIX",
				.driverkit, .ios, .macos, .tvos, .visionos, .watchos => "POWERPC_DARWIN",
				.freebsd, .openbsd, .netbsd => "POWERPC_FREEBSD",
				else => "POWERPC",
			},
			.powerpc64 => "POWERPC",
			.riscv32, .riscv64 => "RISCV",
			.s390x => "S390",
			//.sh => "SH",
			//.sh64 => "SH64",
			.sparc, .sparc64 => "SPARC",
			//.tile => "TILE",
			//.vax => "VAX",
			.wasm32 => "WASM32",
			.x86 => switch (os) {
				.freebsd, .openbsd => "X86_FREEBSD",
				.driverkit, .ios, .macos, .tvos, .visionos, .watchos => "X86_DARWIN",
				.windows => "X86_WIN32",
				else => "X86",
			},
			.x86_64 => switch (os) {
				.windows => "X86_WIN64",
				else => "X86_64",
			},
			.xtensa => "XTENSA",
			else => @panic("unsupported"),
		},
		.VERSION = VERSION,
	});

	const arch_dir = switch (arch) {
		.riscv32, .riscv64 => "src/riscv",
		.s390x => "src/s390",
		.x86_64 => "src/x86",
		inline else => |a| "src/" ++ @tagName(a),
	};

	const arch_srcs: []const []const u8 = switch (arch) {
		//.avr32, .bfin, .cris, .csky, .kvx, .m32r, .m68k, .microblaze,
		//.metag, .nios2, .or1k, .sh, .sh64,
		.aarch64, .arm, .loongarch64, .riscv32, .riscv64, .s390x,
		.x86, .xtensa => &.{ "ffi.c", "sysv.S" },
		//.alpha => &.{ "ffi.c", "osf.S", },
		.arc => &.{ "ffi.c", "arcompact.S" },
		//.frv, .moxie => &.{ "ffi.c", "eabi.S", },
		//.hppa => ...
		//.ia64 => &.{ "ffi.c", "unix.S", },
		//.m88k => &.{ "ffi.c", "obsd.S", },
		.mips => &.{ "ffi.c", "o32.S", "n32.S" },
		.powerpc => switch (os) {
			.aix => &.{
				"ffi_darwin.c",
				"aix.S",
				"aix_closure.S",
			},
			.driverkit, .ios, .macos, .tvos, .visionos, .watchos => &.{
				"ffi_darwin.c",
				"darwin.S",
				"darwin_closure.S",
			},
			.freebsd, .openbsd, .netbsd => &.{
				"ffi.c",
				"ffi_sysv.c",
				"sysv.S",
				"ppc_closure.S",
			},
			else => &.{
				"ffi.c",
				"ffi_sysv.c",
				"ffi_linux64.c",
				"sysv.S",
				"ppc_closure.S",
				"linux64.S",
				"linux64_closure.S",
			},
		},
		.sparc => &.{ "ffi.c", "ffi64.c", "v8.S", "v9.S" },
		//.tile => &.{ "ffi.c", "tile.S" },
		//.vax => &.{ "ffi.c", "elfbsd.S" },
		.wasm32 => &.{ "ffi.c" },
		.x86_64 => switch (os) {
			.driverkit, .ios, .macos, .tvos, .visionos, .watchos => &.{
				"ffi64.c",
				"unix64.S",
				"ffiw64.c",
				"win64.S",
			},
			.windows => &.{
				"ffiw64.c",
				"win64.S",
			},
			else => switch (abi) {
				.gnux32, .muslx32 => &.{
					"ffi64.c",
					"unix64.S",
				},
				else => &.{
					"ffi64.c",
					"unix64.S",
					"ffiw64.c",
					"win64.S",
				},
			},
		},
		else => @panic("unsupported"),
	};

	const libffi = b.addLibrary(.{
		.name = "ffi",
		.linkage = linkage,
		.root_module = b.createModule(.{
			.target = target,
			.optimize = optimize,
			.link_libc = true,
		}),
	});
	
	b.installArtifact(libffi);

	libffi.installHeader(ffi_h.getOutputFile(), "ffi.h");
	libffi.installHeader(upstream.path(b.fmt("{s}/ffitarget.h", .{ arch_dir })), "ffitarget.h");

	libffi.setVersionScript(upstream.path("libffi.map.in"));

	libffi.root_module.addConfigHeader(fficonfig_h_defs);
	libffi.root_module.addConfigHeader(ffi_h);

	libffi.root_module.addIncludePath(upstream.path("include"));
	libffi.root_module.addIncludePath(upstream.path(arch_dir));
	libffi.root_module.addIncludePath(fficonfig_h_defs.getOutputDir());
	libffi.root_module.addIncludePath(fficonfig_h.getDirectory());
	libffi.root_module.addIncludePath(ffi_h.getOutputDir());
	
	libffi.addCSourceFiles(.{
		.root = upstream.path("src"),
		.files = &.{
			"closures.c",
			"java_raw_api.c",
			"prep_cif.c",
			"raw_api.c",
			"tramp.c",
			"types.c",
		},
	});
	
	libffi.addCSourceFiles(.{
		.root = upstream.path(arch_dir),
		.files = arch_srcs,
	});
	
	if (enable_debug) {
		libffi.addCSourceFile(.{ .file = upstream.path("src/debug.c") });
	}
}
