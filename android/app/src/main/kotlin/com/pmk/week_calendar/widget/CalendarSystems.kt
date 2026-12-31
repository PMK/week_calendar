package com.pmk.week_calendar.widget

import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.sin

/**
 * How widgets label dates. Keys match the app's Dart `CalendarSystem` names.
 * Every system labels the same Gregorian dates; week numbers stay locale based.
 */
enum class CalendarSystem(val key: String, val label: String) {
    GREGORIAN("gregorian", "Gregorian"),
    FIXED_13("fixed13", "13-month fixed"),
    CHINESE("chinese", "Chinese lunisolar"),
    HEBREW("hebrew", "Hebrew"),
    ISLAMIC("islamic", "Islamic (Hijri)"),
    SOLAR_HIJRI("solarHijri", "Solar Hijri"),
    SAKA("saka", "Sáka"),
    BUDDHIST("buddhist", "Buddhist"),
    JAPANESE("japanese", "Japanese era"),
    BANGLA("bangla", "Bangla"),
    GEEZ("geez", "Geʽez"),
    PANCHANGA("panchanga", "Panchanga"),

    /** 13-month fixed with Year Day on the March equinox; picked for [FIXED_13] by the app's Year Day setting. */
    FIXED_13_EQUINOX("fixed13Equinox", "Spring Equinox Calendar"),
    ;

    val isFixed13: Boolean get() = this == FIXED_13 || this == FIXED_13_EQUINOX

    companion object {
        fun fromKey(key: String?): CalendarSystem? = entries.firstOrNull { it.key == key }

        /** The Calendar type choices ([FIXED_13_EQUINOX] is a [FIXED_13] variant). */
        val choices: List<CalendarSystem> get() = entries.filter { it != FIXED_13_EQUINOX }

        /** [system] with the app's Year Day setting `fixed13Variant` applied. */
        fun withFixed13Variant(system: CalendarSystem, variant: String?): CalendarSystem =
            if (system == FIXED_13 && variant == "springEquinox") FIXED_13_EQUINOX else system
    }
}

/**
 * A day in a [CalendarSystem]. [month] counts from the calendar's first month;
 * [leap] marks a Chinese leap month or a Panchanga adhika month. 13-month fixed:
 * day 29 of month 6 is Leap Day, of another month Year Day (month 13, or with the
 * Spring Equinox variant the month it falls in). Panchanga: [day] is the
 * tithi at sunrise, 1-15 Shukla, 16-30 Krishna. Gregorian, Buddhist and Japanese
 * era keep the Gregorian year, month and day.
 */
data class SystemDate(val year: Int, val month: Int, val day: Int, val leap: Boolean = false)

/**
 * Pure date conversion and labels, mirrored from the app's Dart
 * `lib/calendar_systems.dart` with the same algorithms and results; change both
 * together. Labeling only: events stay on their Gregorian days.
 */
object CalendarSystems {
    /** The Gregorian day [year]-[month]-[day] in [system]. */
    fun dateOf(year: Int, month: Int, day: Int, system: CalendarSystem): SystemDate {
        val rd = rd(year, month, day)
        return when (system) {
            CalendarSystem.GREGORIAN, CalendarSystem.BUDDHIST, CalendarSystem.JAPANESE ->
                SystemDate(year, month, day)
            CalendarSystem.FIXED_13 -> fixedDate(year, rd, springEquinox = false)
            CalendarSystem.FIXED_13_EQUINOX -> fixedDate(year, rd, springEquinox = true)
            CalendarSystem.CHINESE -> chineseDate(rd + JDN_FROM_RD, year)
            CalendarSystem.HEBREW -> hebrewDate(rd, year)
            CalendarSystem.ISLAMIC -> islamicDate(rd)
            CalendarSystem.SOLAR_HIJRI -> solarHijriDate(rd)
            CalendarSystem.SAKA -> sakaDate(rd, year)
            CalendarSystem.BANGLA -> banglaDate(rd, year)
            CalendarSystem.GEEZ -> geezDate(rd)
            CalendarSystem.PANCHANGA -> panchangaDate(rd + JDN_FROM_RD, year, month)
        }
    }

    /** "Leap Day" / "Year Day" for the 13-month fixed days outside any month. */
    fun fixedSpecialDay(date: SystemDate, system: CalendarSystem): String? =
        if (system.isFixed13 && date.day == 29) {
            if (date.month == 6) "Leap Day" else "Year Day"
        } else {
            null
        }

    /** "19", Chinese "Day 19" in full, or the Panchanga tithi: "S10" / "Shukla 10". */
    fun dayLabel(date: SystemDate, system: CalendarSystem, short: Boolean): String {
        if (system == CalendarSystem.CHINESE && !short) return "Day ${date.day}"
        if (system != CalendarSystem.PANCHANGA) return "${date.day}"
        val shukla = date.day <= 15
        val tithi = if (shukla) date.day else date.day - 15
        return if (short) "${if (shukla) "S" else "K"}$tithi" else "${if (shukla) "Shukla" else "Krishna"} $tithi"
    }

    fun monthName(date: SystemDate, system: CalendarSystem, short: Boolean): String {
        val full = when (system) {
            CalendarSystem.GREGORIAN, CalendarSystem.BUDDHIST, CalendarSystem.JAPANESE ->
                GREGORIAN_MONTHS[date.month - 1]
            CalendarSystem.FIXED_13, CalendarSystem.FIXED_13_EQUINOX -> FIXED_MONTHS[date.month - 1]
            CalendarSystem.CHINESE -> return if (short) {
                "${if (date.leap) "LM" else "M"}${date.month}"
            } else {
                "${if (date.leap) "Leap Month" else "Month"} ${date.month}"
            }
            CalendarSystem.HEBREW ->
                (if (hebrewLeap(date.year)) HEBREW_LEAP_MONTHS else HEBREW_MONTHS)[date.month - 1]
            CalendarSystem.ISLAMIC -> ISLAMIC_MONTHS[date.month - 1]
            CalendarSystem.SOLAR_HIJRI -> SOLAR_HIJRI_MONTHS[date.month - 1]
            CalendarSystem.SAKA -> SAKA_MONTHS[date.month - 1]
            CalendarSystem.BANGLA -> BANGLA_MONTHS[date.month - 1]
            CalendarSystem.GEEZ -> GEEZ_MONTHS[date.month - 1]
            CalendarSystem.PANCHANGA -> PANCHANGA_MONTHS[date.month - 1]
        }
        val name = if (short) shortName(full, system) else full
        if (system == CalendarSystem.PANCHANGA && date.leap) {
            return if (short) "A.$name" else "Adhika $name"
        }
        return name
    }

    private fun shortName(full: String, system: CalendarSystem): String = when {
        system == CalendarSystem.ISLAMIC -> ISLAMIC_SHORT_MONTHS[ISLAMIC_MONTHS.indexOf(full)]
        system == CalendarSystem.HEBREW && full.startsWith("Adar ") ->
            if (full == "Adar I") "Ad1" else "Ad2"
        system == CalendarSystem.BANGLA && full == "Asharh" -> "Asa"
        (system == CalendarSystem.SAKA || system == CalendarSystem.PANCHANGA) && full == "Ashadha" -> "Asa"
        (system == CalendarSystem.SAKA || system == CalendarSystem.PANCHANGA) && full == "Ashvin" -> "Asv"
        // Not "Mar", which reads as March.
        system == CalendarSystem.PANCHANGA && full == "Margashirsha" -> "Mrg"
        else -> full.take(3)
    }

    fun yearLabel(date: SystemDate, system: CalendarSystem): String {
        val year = date.year
        return when (system) {
            CalendarSystem.CHINESE -> {
                val cycle = Math.floorMod(year - 4, 60)
                "${STEMS[cycle % 10]}-${BRANCHES[cycle % 12].lowercase()} (${ANIMALS[cycle % 12]})"
            }
            CalendarSystem.ISLAMIC -> "$year AH"
            CalendarSystem.SOLAR_HIJRI -> "$year AP"
            CalendarSystem.SAKA -> "$year SE"
            CalendarSystem.BUDDHIST -> "${year + 543} BE"
            CalendarSystem.JAPANESE -> {
                val key = year * 10000 + date.month * 100 + date.day
                JAPANESE_ERAS.lastOrNull { key >= it.first }
                    ?.let { (start, era) -> "$era ${year - start / 10000 + 1}" }
                    ?: "$year"
            }
            CalendarSystem.BANGLA -> "$year BS"
            CalendarSystem.GEEZ -> "$year EC"
            CalendarSystem.PANCHANGA -> "VS $year"
            CalendarSystem.GREGORIAN, CalendarSystem.FIXED_13, CalendarSystem.FIXED_13_EQUINOX,
            CalendarSystem.HEBREW -> "$year"
        }
    }

    /** "Dec 19", "Sol 12", "Leap Day", "Kis 9", "M11 10", "Mrg S10". */
    fun shortLabel(year: Int, month: Int, day: Int, system: CalendarSystem): String {
        val date = dateOf(year, month, day, system)
        return fixedSpecialDay(date, system)
            ?: "${monthName(date, system, short = true)} ${dayLabel(date, system, short = true)}"
    }

    /**
     * "December 19, 2026", "Kislev 9, 5787", "Month 11 Day 11, Bing-wu (Horse)",
     * "Margashirsha Shukla 10, VS 2083".
     */
    fun longLabel(year: Int, month: Int, day: Int, system: CalendarSystem): String {
        val date = dateOf(year, month, day, system)
        val monthDay = fixedSpecialDay(date, system)
            ?: "${monthName(date, system, short = false)} ${dayLabel(date, system, short = false)}"
        return "$monthDay, ${yearLabel(date, system)}"
    }

    /** Julian day number (at noon) = R.D. + 1721425. */
    private const val JDN_FROM_RD = 1721425

    /** Fixed day number (R.D.): day 1 is Monday, January 1, 1 (Gregorian). */
    private fun rd(year: Int, month: Int, day: Int): Int {
        // Days from civil (Howard Hinnant), shifted from 1970-01-01 to R.D.
        val y = if (month <= 2) year - 1 else year
        val era = Math.floorDiv(y, 400)
        val yearOfEra = y - era * 400
        val dayOfYear = (153 * ((month + 9) % 12) + 2) / 5 + day - 1
        val dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        return era * 146097 + dayOfEra - 719468 + 719163
    }

    private fun isGregorianLeap(year: Int) = year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)

    /** Walks [lengths] from the first month; [dayOfYear] counts from 0. */
    private fun walkMonths(year: Int, dayOfYear: Int, lengths: List<Int>): SystemDate {
        var month = 0
        var day = dayOfYear
        while (month < lengths.size - 1 && day >= lengths[month]) {
            day -= lengths[month]
            month++
        }
        return SystemDate(year, month + 1, day + 1)
    }

    private val GREGORIAN_MONTHS = listOf(
        "January", "February", "March", "April", "May", "June",
        "July", "August", "September", "October", "November", "December",
    )

    // 13-month fixed (International Fixed Calendar).

    private val FIXED_MONTHS = listOf(
        "January", "February", "March", "April", "May", "June", "Sol",
        "July", "August", "September", "October", "November", "December",
    )

    /**
     * 13 months of 28 days. Leap Day (after June 28 in leap years) and Year Day belong
     * to no month: day 29 of month 6 and of the month Year Day follows. International
     * Fixed Calendar: Year Day is the last day, after December 28. Spring Equinox
     * Calendar: Year Day is the (UTC) day of the March equinox, between winter and
     * spring, so later days read one day earlier.
     */
    private fun fixedDate(year: Int, rd: Int, springEquinox: Boolean): SystemDate {
        val newYear = rd(year, 1, 1)
        val dayOfYear = rd - newYear + 1
        val leap = isGregorianLeap(year)
        val yearDay = if (springEquinox) marchEquinoxRd(year) - newYear + 1 else if (leap) 366 else 365
        if (dayOfYear == yearDay) {
            var before = yearDay - 1
            if (leap && before >= 169) before--
            return SystemDate(year, (before - 1) / 28 + 1, 29)
        }
        // Day 1-364 of the 13 months, and 169 for Leap Day in leap years.
        var day = if (dayOfYear > yearDay) dayOfYear - 1 else dayOfYear
        if (leap && day == 169) return SystemDate(year, 6, 29)
        if (leap && day > 169) day--
        return SystemDate(year, (day - 1) / 28 + 1, (day - 1) % 28 + 1)
    }

    /** Periodic terms (A, B, C) of the equinox time (Meeus, Table 27.C). */
    private val EQUINOX_TERMS = listOf(
        Triple(485, 324.96, 1934.136), Triple(203, 337.23, 32964.467),
        Triple(199, 342.08, 20.186), Triple(182, 27.85, 445267.112),
        Triple(156, 73.14, 45036.886), Triple(136, 171.52, 22518.443),
        Triple(77, 222.54, 65928.934), Triple(74, 296.72, 3034.906),
        Triple(70, 243.58, 9037.513), Triple(58, 119.81, 33718.147),
        Triple(52, 297.17, 150.678), Triple(50, 21.02, 2281.226),
        Triple(45, 247.54, 29929.562), Triple(44, 325.15, 31555.956),
        Triple(29, 60.93, 4443.417), Triple(18, 155.12, 67555.328),
        Triple(17, 288.79, 4562.452), Triple(16, 198.04, 62894.029),
        Triple(14, 199.76, 31436.921), Triple(12, 95.39, 14577.848),
        Triple(12, 287.11, 31931.756), Triple(12, 320.81, 34777.259),
        Triple(9, 227.73, 1222.114), Triple(8, 15.45, 16859.074),
    )

    /**
     * R.D. of the UTC day of the March equinox of [year] (Meeus, chapter 27; within
     * about a minute for 1000-3000).
     */
    // shortcut: the 1000-2000 polynomial also serves years before 1000, where the day
    // can be off; add Meeus' -1000..1000 table if those years matter.
    private fun marchEquinoxRd(year: Int): Int {
        val jde0 = if (year >= 2000) {
            val y = (year - 2000) / 1000.0
            2451623.80984 + 365242.37404 * y + 0.05169 * y * y - 0.00411 * y * y * y -
                0.00057 * y * y * y * y
        } else {
            val y = year / 1000.0
            1721139.29189 + 365242.13740 * y + 0.06134 * y * y + 0.00111 * y * y * y -
                0.00071 * y * y * y * y
        }
        val t = (jde0 - 2451545) / 36525
        val w = (35999.373 * t - 2.47) * DEGREE
        val dl = 1 + 0.0334 * cos(w) + 0.0007 * cos(2 * w)
        val sum = EQUINOX_TERMS.sumOf { (a, b, c) -> a * cos((b + c * t) * DEGREE) }
        // Terrestrial time to UT: Delta T in seconds (Espenak & Meeus 2005-2050, else
        // the long-term parabola).
        val dy = year - 2000.0
        val u = (year - 1820) / 100.0
        val deltaT = if (year in 2005..2050) 62.92 + 0.32217 * dy + 0.005589 * dy * dy else -20 + 32 * u * u
        val jd = jde0 + 0.00001 * sum / dl - deltaT / 86400
        return floor(jd + 0.5).toInt() - JDN_FROM_RD
    }

    // Chinese lunisolar: Ho Ngoc Duc's astronomical algorithm at UTC+8.

    private val STEMS = listOf("Jia", "Yi", "Bing", "Ding", "Wu", "Ji", "Geng", "Xin", "Ren", "Gui")
    private val BRANCHES = listOf(
        "Zi", "Chou", "Yin", "Mao", "Chen", "Si", "Wu", "Wei", "Shen", "You", "Xu", "Hai",
    )
    private val ANIMALS = listOf(
        "Rat", "Ox", "Tiger", "Rabbit", "Dragon", "Snake", "Horse", "Goat",
        "Monkey", "Rooster", "Dog", "Pig",
    )

    private const val DEGREE = PI / 180

    private fun mod360(degrees: Double) = degrees - 360 * floor(degrees / 360)

    /** Julian day (UT) of the [k]th new moon after January 1900 (Meeus). */
    private fun newMoon(k: Int): Double {
        val t = k / 1236.85
        val t2 = t * t
        val t3 = t2 * t
        val mean = 2415020.75933 + 29.53058868 * k + 0.0001178 * t2 - 0.000000155 * t3 +
            0.00033 * sin((166.56 + 132.87 * t - 0.009173 * t2) * DEGREE)
        val m = (359.2242 + 29.10535608 * k - 0.0000333 * t2 - 0.00000347 * t3) * DEGREE
        val mp = (306.0253 + 385.81691806 * k + 0.0107306 * t2 + 0.00001236 * t3) * DEGREE
        val f = (21.2964 + 390.67050646 * k - 0.0016528 * t2 - 0.00000239 * t3) * DEGREE
        val c = (0.1734 - 0.000393 * t) * sin(m) +
            0.0021 * sin(2 * m) -
            0.4068 * sin(mp) +
            0.0161 * sin(2 * mp) -
            0.0004 * sin(3 * mp) +
            0.0104 * sin(2 * f) -
            0.0051 * sin(m + mp) -
            0.0074 * sin(m - mp) +
            0.0004 * sin(2 * f + m) -
            0.0004 * sin(2 * f - m) -
            0.0006 * sin(2 * f + mp) +
            0.0010 * sin(2 * f - mp) +
            0.0005 * sin(2 * mp + m)
        val deltaT = if (t < -11) {
            0.001 + 0.000839 * t + 0.0002261 * t2 - 0.00000845 * t3 - 0.000000081 * t * t3
        } else {
            -0.000278 + 0.000265 * t + 0.000262 * t2
        }
        return mean + c - deltaT
    }

    /** Tropical longitude of the sun in degrees (Meeus, low precision). */
    private fun sunLongitude(jd: Double): Double {
        val t = (jd - 2451545.0) / 36525
        val t2 = t * t
        val m = (357.52910 + 35999.05030 * t - 0.0001559 * t2 - 0.00000048 * t * t2) * DEGREE
        val l0 = 280.46645 + 36000.76983 * t + 0.0003032 * t2
        val dl = (1.914600 - 0.004817 * t - 0.000014 * t2) * sin(m) +
            (0.019993 - 0.000101 * t) * sin(2 * m) +
            0.000290 * sin(3 * m)
        return mod360(l0 + dl)
    }

    private const val CHINA_OFFSET = 8.0 / 24

    private fun chineseNewMoonDay(k: Int) = floor(newMoon(k) + 0.5 + CHINA_OFFSET).toInt()

    /** Sun's 30-degree sector (0..11) at the start of local day [jdn]. */
    private fun chineseSunSector(jdn: Int) = floor(sunLongitude(jdn - 0.5 - CHINA_OFFSET) / 30).toInt()

    /** Start of the lunar month containing the winter solstice of [year]. */
    private fun chineseMonth11(year: Int): Int {
        val k = floor((rd(year, 12, 31) + JDN_FROM_RD - 2415021) / 29.530588853).toInt()
        val newMoon = chineseNewMoonDay(k)
        return if (chineseSunSector(newMoon) >= 9) chineseNewMoonDay(k - 1) else newMoon
    }

    /** Months after month 11 [a11] until the first month without a principal term. */
    private fun chineseLeapOffset(a11: Int): Int {
        val k = floor((a11 - 2415021.076998695) / 29.530588853 + 0.5).toInt()
        var i = 1
        var sector = chineseSunSector(chineseNewMoonDay(k + i))
        var last: Int
        do {
            last = sector
            i++
            sector = chineseSunSector(chineseNewMoonDay(k + i))
        } while (sector != last && i < 14)
        return i - 1
    }

    /** The year is the Gregorian year in which the lunar year starts. */
    private fun chineseDate(jdn: Int, gregorianYear: Int): SystemDate {
        var k = floor((jdn - 2415021.076998695) / 29.530588853).toInt()
        // The mean-moon guess can be a month off near a new moon.
        while (chineseNewMoonDay(k) > jdn) k--
        while (chineseNewMoonDay(k + 1) <= jdn) k++
        val monthStart = chineseNewMoonDay(k)
        var a11 = chineseMonth11(gregorianYear)
        var b11 = a11
        var year: Int
        if (a11 >= monthStart) {
            year = gregorianYear
            a11 = chineseMonth11(gregorianYear - 1)
        } else {
            year = gregorianYear + 1
            b11 = chineseMonth11(gregorianYear + 1)
        }
        val diff = (monthStart - a11) / 29
        var month = diff + 11
        var leap = false
        if (b11 - a11 > 365) {
            val leapDiff = chineseLeapOffset(a11)
            if (diff >= leapDiff) {
                month = diff + 10
                leap = diff == leapDiff
            }
        }
        if (month > 12) month -= 12
        if (month >= 11 && diff < 4) year -= 1
        return SystemDate(year, month, jdn - monthStart + 1, leap)
    }

    // Hebrew (arithmetic, Calendrical Calculations). Months count from Tishrei.

    private val HEBREW_MONTHS = listOf(
        "Tishrei", "Heshvan", "Kislev", "Tevet", "Shevat", "Adar",
        "Nisan", "Iyar", "Sivan", "Tammuz", "Av", "Elul",
    )
    private val HEBREW_LEAP_MONTHS = listOf(
        "Tishrei", "Heshvan", "Kislev", "Tevet", "Shevat", "Adar I", "Adar II",
        "Nisan", "Iyar", "Sivan", "Tammuz", "Av", "Elul",
    )

    private fun hebrewLeap(year: Int) = Math.floorMod(7 * year + 1, 19) < 7

    private fun hebrewElapsedDays(year: Int): Long {
        val months = Math.floorDiv(235L * year - 234, 19L)
        val parts = 12084 + 13753 * months
        val days = 29 * months + parts / 25920
        return if (Math.floorMod(3 * (days + 1), 7L) < 3) days + 1 else days
    }

    /** R.D. of 1 Tishrei of [year]. */
    private fun hebrewNewYear(year: Int): Int {
        val previous = hebrewElapsedDays(year - 1)
        val current = hebrewElapsedDays(year)
        val next = hebrewElapsedDays(year + 1)
        val correction = when {
            next - current == 356L -> 2
            current - previous == 382L -> 1
            else -> 0
        }
        return (-1373427 + current + correction).toInt()
    }

    private fun hebrewDate(rd: Int, gregorianYear: Int): SystemDate {
        var year = gregorianYear + 3761
        if (rd < hebrewNewYear(year)) year--
        val start = hebrewNewYear(year)
        val length = hebrewNewYear(year + 1) - start
        val adar = if (hebrewLeap(year)) listOf(30, 29) else listOf(29)
        return walkMonths(
            year,
            rd - start,
            listOf(30, if (length % 10 == 5) 30 else 29, if (length % 10 == 3) 29 else 30, 29, 30) +
                adar + listOf(30, 29, 30, 29, 30, 29),
        )
    }

    // Islamic: tabular civil calendar (Friday epoch, 11 leap years in 30).
    // shortcut: arithmetic, can differ a day or two from sighting or Umm al-Qura;
    // use a published table if users need the official dates.

    private val ISLAMIC_MONTHS = listOf(
        "Muharram", "Safar", "Rabi I", "Rabi II", "Jumada I", "Jumada II",
        "Rajab", "Shaban", "Ramadan", "Shawwal", "Dhu al-Qadah", "Dhu al-Hijjah",
    )
    private val ISLAMIC_SHORT_MONTHS = listOf(
        "Muh", "Saf", "Rab1", "Rab2", "Jum1", "Jum2", "Raj", "Sha", "Ram", "Shw", "DhQ", "DhH",
    )
    private const val ISLAMIC_EPOCH = 227015

    /** R.D. of the first day of [month] in [year]. */
    private fun islamicMonthStart(year: Int, month: Int) =
        29 * (month - 1) + Math.floorDiv(6 * month - 1, 11) + (year - 1) * 354 +
            Math.floorDiv(3 + 11 * year, 30) + ISLAMIC_EPOCH

    private fun islamicDate(rd: Int): SystemDate {
        val year = Math.floorDiv(30 * (rd - ISLAMIC_EPOCH) + 10646, 10631)
        val month = minOf(12, Math.floorDiv(11 * (rd - islamicMonthStart(year, 1)) + 330, 325))
        return SystemDate(year, month, rd - islamicMonthStart(year, month) + 1)
    }

    // Solar Hijri: ICU's 33-year arithmetic (8 leap years in 33).

    private val SOLAR_HIJRI_MONTHS = listOf(
        "Farvardin", "Ordibehesht", "Khordad", "Tir", "Mordad", "Shahrivar",
        "Mehr", "Aban", "Azar", "Dey", "Bahman", "Esfand",
    )

    private fun solarHijriDate(rd: Int): SystemDate {
        val days = rd + JDN_FROM_RD - 1948320
        val year = 1 + Math.floorDiv(33 * days + 3, 12053)
        val dayOfYear = days - (365 * (year - 1) + Math.floorDiv(8 * year + 21, 33))
        return walkMonths(year, dayOfYear, listOf(31, 31, 31, 31, 31, 31, 30, 30, 30, 30, 30, 30))
    }

    // Sáka (Indian national calendar): Chaitra 1 is March 22 (21 in leap years).

    private val SAKA_MONTHS = listOf(
        "Chaitra", "Vaishakha", "Jyeshtha", "Ashadha", "Shravana", "Bhadra",
        "Ashvin", "Kartika", "Agrahayana", "Pausha", "Magha", "Phalguna",
    )

    private fun sakaStart(year: Int) = rd(year, 3, if (isGregorianLeap(year)) 21 else 22)

    private fun sakaDate(rd: Int, gregorianYear: Int): SystemDate {
        val year = if (rd >= sakaStart(gregorianYear)) gregorianYear else gregorianYear - 1
        return walkMonths(
            year - 78,
            rd - sakaStart(year),
            listOf(if (isGregorianLeap(year)) 31 else 30, 31, 31, 31, 31, 31, 30, 30, 30, 30, 30, 30),
        )
    }

    // Bangla: Bangladesh's revised calendar (2019): Boishakh 1 is April 14.

    private val BANGLA_MONTHS = listOf(
        "Boishakh", "Joishtho", "Asharh", "Srabon", "Bhadro", "Ashwin",
        "Kartik", "Ogrohayon", "Poush", "Magh", "Falgun", "Choitro",
    )

    private fun banglaDate(rd: Int, gregorianYear: Int): SystemDate {
        val year = if (rd >= rd(gregorianYear, 4, 14)) gregorianYear else gregorianYear - 1
        return walkMonths(
            year - 593,
            rd - rd(year, 4, 14),
            listOf(31, 31, 31, 31, 31, 31, 30, 30, 30, 30, if (isGregorianLeap(year + 1)) 30 else 29, 30),
        )
    }

    // Geʽez (Ethiopian, Amete Mihret): 12 months of 30 days and Pagume.

    private val GEEZ_MONTHS = listOf(
        "Meskerem", "Tikimt", "Hidar", "Tahsas", "Tir", "Yekatit", "Megabit",
        "Miyazya", "Ginbot", "Sene", "Hamle", "Nehase", "Pagume",
    )
    private const val GEEZ_EPOCH = 2796

    private fun geezDate(rd: Int): SystemDate {
        val year = Math.floorDiv(4 * (rd - GEEZ_EPOCH) + 1463, 1461)
        val newYear = GEEZ_EPOCH - 1 + 365 * (year - 1) + Math.floorDiv(year, 4) + 1
        return SystemDate(year, (rd - newYear) / 30 + 1, (rd - newYear) % 30 + 1)
    }

    // Japanese eras. Gregorian months and days; years count from the era start.

    private val JAPANESE_ERAS = listOf(
        18680908 to "Meiji",
        19120730 to "Taishō",
        19261225 to "Shōwa",
        19890108 to "Heisei",
        20190501 to "Reiwa",
    )

    // Panchanga: amanta lunar months (new moon to new moon) named by the sun's
    // sidereal sign (Lahiri) at the new moon; tithi = moon-sun elongation / 12.
    // shortcut: tithi taken at 06:00 IST for all of India instead of local
    // sunrise, and truncated Meeus series (minutes of error); dates within about
    // an hour of a tithi change can be off by one. Use a full ephemeris and the
    // user's location if exact local panchangam days are needed.

    private val PANCHANGA_MONTHS = listOf(
        "Chaitra", "Vaishakha", "Jyeshtha", "Ashadha", "Shravana", "Bhadrapada",
        "Ashvin", "Kartika", "Margashirsha", "Pausha", "Magha", "Phalguna",
    )

    /** D, M, M', F and amplitude in 1e-6 degrees from Meeus table 47.A. */
    private val MOON_TERMS = listOf(
        intArrayOf(0, 0, 1, 0, 6288774), intArrayOf(2, 0, -1, 0, 1274027),
        intArrayOf(2, 0, 0, 0, 658314), intArrayOf(0, 0, 2, 0, 213618),
        intArrayOf(0, 1, 0, 0, -185116), intArrayOf(0, 0, 0, 2, -114332),
        intArrayOf(2, 0, -2, 0, 58793), intArrayOf(2, -1, -1, 0, 57066),
        intArrayOf(2, 0, 1, 0, 53322), intArrayOf(2, -1, 0, 0, 45758),
        intArrayOf(0, 1, -1, 0, -40923), intArrayOf(1, 0, 0, 0, -34720),
        intArrayOf(0, 1, 1, 0, -30383), intArrayOf(2, 0, 0, -2, 15327),
        intArrayOf(0, 0, 1, 2, -12528), intArrayOf(0, 0, 1, -2, 10980),
        intArrayOf(4, 0, -1, 0, 10675), intArrayOf(0, 0, 3, 0, 10034),
        intArrayOf(4, 0, -2, 0, 8548), intArrayOf(2, 1, -1, 0, -7888),
        intArrayOf(2, 1, 0, 0, -6766), intArrayOf(1, 0, -1, 0, -5163),
        intArrayOf(1, 1, 0, 0, 4987), intArrayOf(2, -1, 1, 0, 4036),
        intArrayOf(2, 0, 2, 0, 3994), intArrayOf(4, 0, 0, 0, 3861),
        intArrayOf(2, 0, -3, 0, 3665), intArrayOf(0, 1, -2, 0, -2689),
        intArrayOf(2, 0, -1, 2, -2602), intArrayOf(2, -1, -2, 0, 2390),
        intArrayOf(1, 0, 1, 0, -2348), intArrayOf(2, -2, 0, 0, 2236),
    )

    /** Tropical longitude of the moon in degrees (Meeus chapter 47, truncated). */
    private fun moonLongitude(jd: Double): Double {
        val t = (jd - 2451545.0) / 36525
        val l = 218.3164477 + 481267.88123421 * t
        val d = 297.8501921 + 445267.1114034 * t
        val m = 357.5291092 + 35999.0502909 * t
        val mp = 134.9633964 + 477198.8675055 * t
        val f = 93.2720950 + 483202.0175233 * t
        var sum = 3958 * sin((119.75 + 131.849 * t) * DEGREE) + 1962 * sin((l - f) * DEGREE)
        for (term in MOON_TERMS) {
            sum += term[4] * sin((term[0] * d + term[1] * m + term[2] * mp + term[3] * f) * DEGREE)
        }
        return mod360(l + sum / 1e6)
    }

    /** Sidereal sign of the sun (0 = Mesha) with the Lahiri ayanamsa. */
    private fun siderealSign(jd: Double): Int {
        val ayanamsa = 23.857 + 1.397 * (jd - 2451545.0) / 36525
        return floor(mod360(sunLongitude(jd) - ayanamsa) / 30).toInt()
    }

    /** The year is Vikram Samvat, which starts with Chaitra. */
    private fun panchangaDate(jdn: Int, gregorianYear: Int, gregorianMonth: Int): SystemDate {
        val sunrise = jdn - 0.5 + 0.5 / 24 // 00:30 UT is 06:00 IST.
        val elongation = mod360(moonLongitude(sunrise) - sunLongitude(sunrise))
        var k = floor((sunrise - 2415020.75933) / 29.53058868).toInt()
        while (newMoon(k + 1) <= sunrise) k++
        while (newMoon(k) > sunrise) k--
        val sign = siderealSign(newMoon(k))
        val month = (sign + 1) % 12 + 1
        return SystemDate(
            year = gregorianYear + 57 - if (gregorianMonth <= 4 && month >= 10) 1 else 0,
            month = month,
            day = floor(elongation / 12).toInt() + 1,
            leap = sign == siderealSign(newMoon(k + 1)),
        )
    }
}
