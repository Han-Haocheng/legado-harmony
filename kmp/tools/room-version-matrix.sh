#!/usr/bin/env bash
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)" || exit 1   # 独立仓：kmp/ 就在仓根下
export JAVA_HOME=/usr/lib/jvm/java-21-openjdk
export PATH=$JAVA_HOME/bin:$PATH
export GRADLE_USER_HOME=/mnt/d/Project/legado-with-MD3/.refs/kmp-eval/gh
export KONAN_DATA_DIR=/mnt/d/Project/legado-with-MD3/.refs/kmp-eval/kn
export LD_LIBRARY_PATH=/mnt/d/Project/legado-with-MD3/.refs/kmp-eval/libxml2
OUT=/mnt/d/Project/legado-with-MD3/.refs/kmp-eval/room-matrix.txt
: > $OUT
GEN=shared/build/generated/ksp/ohosArm64/ohosArm64Main/kotlin/kspprobe/ProbeDb_Impl.kt
run() {
  rt="$1"; cv="$2"; do_compile="$3"
  sed -i "s|^room3 = \".*\"|room3 = \"$rt\"|" gradle/libs.versions.toml
  sed -i "s|room3-compiler:[^\"']*|room3-compiler:$cv|" shared/build.gradle.kts
  rm -rf shared/build/generated/ksp shared/build/kspCaches
  timeout 400 ./gradlew :shared:kspKotlinOhosArm64 --console=plain --no-configuration-cache > /tmp/ksp-$cv.log 2>&1
  ksp=$?
  sig=$(grep -o "suspend fun createAllTables" $GEN 2>/dev/null | head -1)
  [ -z "$sig" ] && sig=$(grep -o "fun createAllTables" $GEN 2>/dev/null | head -1)
  [ -z "$sig" ] && sig="NO_GEN"
  comp="-"
  if [ "$do_compile" = "1" ] && [ "$ksp" = "0" ]; then
    timeout 500 ./gradlew :shared:compileKotlinOhosArm64 --console=plain --no-configuration-cache > /tmp/comp-$cv.log 2>&1
    comp=$?
  fi
  echo "rt=$rt cv=$cv ksp=$ksp sig=$sig compile=$comp" >> $OUT
}
run 3.0.0-alpha01-1.1.0-02 3.0.0-alpha02 0
run 3.0.0-alpha01-1.1.0-02 3.0.0-alpha03 0
run 3.0.0-alpha01-1.1.0-02 3.0.0-alpha04 0
run 3.0.0-alpha01-1.1.0-02 3.0.0-alpha05 0
run 3.0.0-alpha01-1.1.0-02 3.0.0 0
run 3.0.0-alpha01-1.1.0-02 3.0.2 0
run 3.0.2-0.1.0-02 3.0.2 1
run 3.0.2-0.1.0-03 3.0.3 1
run 3.0.0-alpha01-1.1.0 3.0.0-alpha01 1
echo DONE >> $OUT
