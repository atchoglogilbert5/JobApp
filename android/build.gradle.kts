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

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

// AGP 9.3.1 crashes in JavaDocParser while linting FlutterFire libraries.
// Keep the application lint checks and all non-Firebase plugin checks.
subprojects {
    if (name in setOf("firebase_core", "firebase_auth", "cloud_firestore")) {
        tasks.configureEach {
            if (name.startsWith("lintVital")) enabled = false
        }
    }
}
