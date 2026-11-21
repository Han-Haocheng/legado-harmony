plugins {
    alias(libs.plugins.kotlinMultiplatform)
    alias(libs.plugins.kotlinSerialization)
    alias(libs.plugins.ksp)
}

kotlin {
    ohosArm64 {
        binaries.sharedLib {
            baseName = "kmpapp"
            linkerOpts("-lz")
        }
    }

    // KSP 探针：Room3 的注解处理器能否对 ohosArm64 目标生成代码
    sourceSets {
        commonMain.dependencies {
            implementation(libs.kotlinx.coroutines.core)
            implementation(libs.kotlinx.serialization.json)
            implementation(libs.room3.runtime)
        }
    }
}

dependencies {
    add("kspOhosArm64", "androidx.room3:room3-compiler:3.0.2")
}
