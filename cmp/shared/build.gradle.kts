plugins {
    alias(libs.plugins.kotlinMultiplatform)
    alias(libs.plugins.composeMultiplatform)
    alias(libs.plugins.composeCompiler)
}

val rendererBackend = (findProperty("rendererBackend") as String?) ?: "skia"

kotlin {
    ohosArm64 {
        binaries.sharedLib {
            baseName = "kn"
            export(libs.compose.multiplatform.export)
            linkerOpts("-lz")
            // skiko 的 OHOS klib 引用了 __gnu_objc_personality_v0（OHOS musl 无 libobjc 提供），
            // 这里链一个空实现只为满足静态重定位；试点不依赖 ObjC 异常路径。
            linkerOpts("${rootProject.layout.projectDirectory}/third_party/objc_personality_stub.o")
            if (rendererBackend == "fusion-renderer") {
                linkerOpts(
                    "-lnative_drawing", "-limage_source", "-lpixelmap", "-lpixelmap_ndk.z",
                    "-lnative_window", "-lace_napi.z", "-lhilog_ndk.z", "-lhitrace_ndk.z",
                    "-luv", "-lunwind", "-licu",
                )
            }
        }
        compilations.getByName("main") {
            val resource by cinterops.creating {
                defFile(file("src/ohosMain/cinterop/resource.def"))
                includeDirs(file("src/ohosMain/cinterop/include"))
            }
        }
    }

    sourceSets {
        commonMain.dependencies {
            implementation(compose.runtime)
            implementation(compose.foundation)
            implementation(compose.material3)
            implementation(compose.ui)
        }
        val ohosMain = create("ohosMain").apply {
            dependsOn(commonMain.get())
        }
        ohosMain.dependencies {
            api(libs.compose.multiplatform.export)
        }
        getByName("ohosArm64Main").dependsOn(ohosMain)
    }
}
