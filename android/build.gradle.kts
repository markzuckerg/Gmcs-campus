allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

// screen_protector 1.5.3 skips the Kotlin plugin on AGP 9 and never compiles
// ScreenProtectorPlugin.kt, so the app Java compile cannot see the class.
subprojects {
    pluginManager.withPlugin("com.android.library") {
        val kotlinSources = file("src/main/kotlin")
        if (kotlinSources.exists() &&
            !pluginManager.hasPlugin("org.jetbrains.kotlin.android")
        ) {
            pluginManager.apply("org.jetbrains.kotlin.android")
        }
    }
    pluginManager.withPlugin("org.jetbrains.kotlin.android") {
        extensions.findByType(org.jetbrains.kotlin.gradle.dsl.KotlinAndroidProjectExtension::class.java)
            ?.compilerOptions {
                jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
            }
    }
}

// flutter_webrtc 0.12.12 still compiles against android-31, which fails
// AAR metadata checks for the AndroidX libraries resolved by this app.
subprojects {
    pluginManager.withPlugin("com.android.library") {
        val components = extensions.findByName("androidComponents") ?: return@withPlugin
        val finalizeDsl = components.javaClass.methods.firstOrNull {
            it.name == "finalizeDsl" &&
                it.parameterCount == 1 &&
                it.parameterTypes[0].name == "org.gradle.api.Action"
        } ?: return@withPlugin
        finalizeDsl.invoke(
            components,
            object : Action<Any> {
                override fun execute(dsl: Any) {
                    val current = dsl.javaClass.methods.firstOrNull {
                        it.name == "getCompileSdk" && it.parameterCount == 0
                    }?.invoke(dsl) as? Int ?: 0
                    if (current in 1..35) {
                        dsl.javaClass.methods.firstOrNull {
                            it.name == "setCompileSdk" && it.parameterCount == 1
                        }?.invoke(dsl, 36)
                    }
                }
            },
        )
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
