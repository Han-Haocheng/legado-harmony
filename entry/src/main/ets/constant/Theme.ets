/**
 * 应用主题枚举（逻辑层 1:1）。上游：app/src/main/java/io/legado/app/constant/Theme.kt（4 行），
 * pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd。
 *
 * 上游：`enum class Theme { Dark, Light, Auto; }`——成员名与顺序逐字保留，显式取值 0/1/2 对应
 * Kotlin ordinal。注意与 view/Theme.ets（本端主题色板类，同名异物）无关。
 */
export enum Theme {
  Dark = 0,
  Light = 1,
  Auto = 2,
}
