# Reminder phrases

The behaviour of `ReminderParser`, and its test cases. The clock stands at Friday 2026-12-25 22:00 in Asia/Ho_Chi_Minh.
Decided in ADR 0006. ⚠ marks a phrase that people read in two ways: the first reading is ours, and an alternative that is
named here is offered beside it. Dates are 2026 for December and 2027 otherwise.

## Rules
1. Dates are day/month in Vietnamese. In English they follow the system region.
2. Weeks start on Monday. "Tuần sau" and "next + weekday" both mean the next calendar week.
3. Default times, all adjustable: morning or date only 09:00, noon 12:00, afternoon 15:00, evening 20:00, "đêm" and "khuya" 23:00. English "night" and "tonight" are the evening.
4. A bare hour from 1 to 6 means afternoon; 7 to 12 is taken as written; 13 to 24 is literal. In English with no day, use the next time the clock shows that hour.
5. A time already past is never silently moved if the user named the day. The result is marked as past, with the next possible time as the alternative.
6. "h" after a number is a clock time. "h nữa", "tiếng nữa" and "in Xh" are durations.
7. A phrase is understood completely or not at all. Words that belong to it and that we cannot read or express, such as "trừ chủ nhật", "every other month", a 31st in a month without one, or "thứ 2 tháng sau", give no reminder.
8. "Chiều" and "afternoon" are after noon for every hour from 1 to 11, without another reading beside it.
9. In a range the start counts. The parts of the day and the day itself may stand at its end only: "7h tối đến 9h tối mai" starts tomorrow, "22h đến 6h sáng mai" starts tonight.
10. Minutes in words count when a part of the day, a day or the end of the phrase follows, or from fifteen on. Not when they count something: "9 giờ ba người họp" is nine o'clock.
11. Without accents "toi nay" is "tối nay" and "thang sau" is next month, never June. "Mốt" and "rằm" alone need their accents: "mot" is one, and "ram" is memory.
12. In English a bare number before a day with a part of the day is an hour from 5 to 11 only: "9 tonight". Not after a word that counts or names something: "take 5 tonight", "Game 7 tonight", "pages 5-7 tonight". After any other word it is the hour, with the default time as the alternative. A time that is already known stays, and the day after such a number still counts: "at 9 or 10 tomorrow morning" is nine.
13. Several weekdays count when the phrase repeats: "mỗi", "hàng tuần", "every", "every week", or English plurals ("Mondays and Thursdays"). They stand side by side, with a comma, "và", "and", "&" or nothing between them; after a Vietnamese weekday the number alone is enough ("thứ 2, 4, 6"). A number that counts or is an hour is no day: "mỗi thứ 2, 4 người trực", "mỗi thứ 2, 3 lớp", "mỗi thứ 2, 4h". So one number alone after a named day is a day only at the end of the phrase or before a time, "hàng tuần", "buổi sáng" or "ca tối"; before a part of the day or a word we do not know it is none: "thứ 2, 7 tối", "mỗi thứ 2, 5 nhân viên", "mỗi thứ 2 và 4 đi bơi". Two numbers and more are days: "mỗi thứ 2, 4, 6 đi bơi". Without repetition the first day counts, as before.
14. Weekdays are also joined by "-" and "/": "thứ 2-4-6", "Mon/Wed/Fri". "Đến", "to" and "through" make a range. So does a dash between two days in English, and in Vietnamese when it goes from Monday to Friday or later, or ends on Sunday: "thứ 2-6", "T2-T7". Otherwise a Vietnamese dash lists the days, as classes are written: "thứ 3-5" is Tuesday and Thursday, whatever follows; with spaces around the dash rule 13 holds for the number. Monday to Friday repeats without another word when a time stands beside it ("T2-T6 8h30"), and so does what is added to it ("T2-T6 và CN 8h").
15. "Cách ngày", "mỗi 2 ngày", "2 ngày một lần", "every other day", "every 3rd day" and "every 2 nights" repeat after that many days, from the first time on. "Every other night" alone names no time and needs "remind me", as "every day" does. Beside another day it counts only when nothing but "then", "starting" or the like stands between: "tomorrow at 9am and then every other day". "Cách ngày cưới 2 tuần" is a distance, as is "cách ngày" before any number of days, weeks or months. A habit in the sentence before ("I run every other day. Remind me tomorrow at 2pm") is not what is asked for.
16. An early notice stands right after the word that asks: "nhắc (tôi) trước 3 ngày", "nhắc sớm 1 tuần", "nhắc 3 ngày trước", "báo trước 30 phút", "remind me an hour before / early / ahead / in advance". The rest is read as if it were not there, and has to name a time or day of its own. "Trước 3 giờ chiều" and "trước 5 tháng 3" are a time and a date; "nhắc trước 2h" is two hours only when another time is named, and from 5h on always a time. A notice that is too long, such as two years, leaves nothing understood. "Báo trước" in the middle of a sentence is about somebody else.

## Vietnamese phrases (from Friday 2026-12-25 22:00)
⚠ marks an ambiguous phrase. Dates are 2026 for December, 2027 otherwise.

| # | Phrase | Meaning |
|---|---|---|
| 1 | nhắc tôi 9h tối mai | Sat 26/12 21:00 |
| 2 | 21h mai họp | Sat 26/12 21:00 |
| 3 | 9 giờ rưỡi tối mai | Sat 26/12 21:30 |
| 4 | 9h30 sáng mai | Sat 26/12 09:30 |
| 5 | 9g30 sáng mai (Southern "g") | Sat 26/12 09:30 |
| 6 | 9h kém 15 tối mai | Sat 26/12 20:45 |
| 7 | tối mai gọi mẹ | Sat 26/12 20:00 |
| 8 | sáng mai | Sat 26/12 09:00 |
| 9 | trưa mai | Sat 26/12 12:00 |
| 10 | 3h chiều mai | Sat 26/12 15:00 |
| 11 | mai 9h ⚠ | Sat 26/12 09:00; alternative 21:00 |
| 12 | 9h30 ⚠ | Sat 26/12 09:30; alternative 21:30 |
| 13 | 21h | Sat 26/12 21:00 (today's has passed) |
| 14 | 11h ⚠ | Sat 26/12 11:00; offer tonight 23:00 |
| 15 | 3h họp ⚠ | Sat 26/12 15:00; alternative 03:00 |
| 16 | 15p nữa | Fri 25/12 22:15 |
| 17 | nửa tiếng nữa | Fri 25/12 22:30 |
| 18 | 1 tiếng rưỡi nữa | Fri 25/12 23:30 |
| 19 | 2h nữa | Sat 26/12 00:00 |
| 20 | tối nay ⚠ | 20:00 has passed; suggest 23:00 |
| 21 | 9h tối nay ⚠ | Passed; ask, offer tomorrow 21:00 |
| 22 | 12h đêm nay ⚠ | Sat 26/12 00:00 |
| 23 | 1h sáng mai ⚠ | Sat 26/12 01:00, only 3 hours away |
| 24 | ngày kia ⚠ | Sun 27/12 09:00 |
| 25 | mốt (Southern) | Sun 27/12 09:00 |
| 26 | 3 ngày nữa ⚠ | Mon 28/12 09:00; alternative 22:00 |
| 27 | 1 tuần nữa ⚠ | Fri 1/1 09:00; alternative 22:00 |
| 28 | thứ hai 9h | Mon 28/12 09:00 |
| 29 | thứ hai tuần sau ⚠ | Mon 28/12 09:00; some mean 4/1 |
| 30 | thứ 2 tuần sau nữa | Mon 4/1 09:00 |
| 31 | thứ 6 ⚠ | Fri 1/1 09:00 (today is Friday) |
| 32 | thứ 6 tuần này ⚠ | Today; time has passed, ask |
| 33 | chiều T7 | Sat 26/12 15:00 |
| 34 | CN 8h sáng | Sun 27/12 08:00 |
| 35 | tối thứ 4 | Wed 30/12 20:00 |
| 36 | cuối tuần ⚠ | Sat 26/12 09:00; alternative Sunday |
| 37 | cuối tuần sau ⚠ | Sat 2/1 09:00 |
| 38 | đầu tuần sau | Mon 28/12 09:00 |
| 39 | cuối tháng ⚠ | Thu 31/12 09:00 |
| 40 | đầu tháng sau ⚠ | Fri 1/1 09:00 |
| 41 | ngày 5 | Tue 5/1 09:00 |
| 42 | mùng 5 ⚠ | Tue 5/1 09:00; offer lunar Tue 12/1 |
| 43 | mùng 5 Tết | Wed 10/2 09:00 |
| 44 | rằm này | Fri 22/1 09:00 (lunar 15/12) |
| 45 | 30/12 lúc 14h | Wed 30/12 14:00 |
| 46 | 5/1 9h | Tue 5/1 09:00 |
| 47 | ngày 20/12 ⚠ | Passed; ask, offer 20/12/2027 |
| 48 | giao thừa ⚠ | Fri 5/2 20:00; alternative 31/12 |
| 49 | mỗi sáng thứ 2 | Every Monday 09:00, from 28/12 |
| 50 | hàng ngày 8h sáng | Daily 08:00, from 26/12 |
| 51 | ngày 5 hàng tháng | Monthly on the 5th 09:00, from 5/1 |
| 52 | mùng 1 âm hàng tháng | Every lunar month 09:00, from Fri 8/1 |
| 53 | nhac toi 9h toi mai (no accents) | Sat 26/12 21:00 |
| 54 | 9h gọi chị Mai ⚠ | Sat 26/12 09:00; "Mai" is a name here |
| 55 | 8h–9h sáng mai họp | Sat 26/12 08:00 (start of range) |

Two traps for the tests:
- "toi" without accents can be "tôi" (me) or "tối" (evening).
- "mai", "ba", "tư" and "năm" are also ordinary words or names.

## English phrases

| # | Phrase | Meaning |
|---|---|---|
| 1 | remind me at 9pm tomorrow | Sat 26/12 21:00 |
| 2 | tomorrow at 9 ⚠ | Sat 26/12 09:00; alternative 21:00 |
| 3 | tomorrow 9:30am | Sat 26/12 09:30 |
| 4 | half past nine tomorrow ⚠ | Sat 26/12 09:30 |
| 5 | quarter to 9 tomorrow night | Sat 26/12 20:45 |
| 6 | tomorrow morning | Sat 26/12 09:00 |
| 7 | tomorrow noon | Sat 26/12 12:00 |
| 8 | tomorrow afternoon | Sat 26/12 15:00 |
| 9 | tomorrow night | Sat 26/12 20:00 |
| 10 | at 9 | Sat 26/12 09:00 |
| 11 | at 11 ⚠ | Fri 25/12 23:00; alternative tomorrow 11:00 |
| 12 | at 3 ⚠ | Sat 26/12 15:00; alternative 03:00 |
| 13 | 21:00 | Sat 26/12 21:00 |
| 14 | in 15 minutes | Fri 25/12 22:15 |
| 15 | in 15m ⚠ | Fri 25/12 22:15; never metres or months |
| 16 | in half an hour | Fri 25/12 22:30 |
| 17 | in an hour and a half | Fri 25/12 23:30 |
| 18 | in 2h | Sat 26/12 00:00 |
| 19 | tonight ⚠ | 20:00 has passed; suggest 23:00 |
| 20 | tonight at 9 ⚠ | Passed; ask |
| 21 | midnight ⚠ | Sat 26/12 00:00 |
| 22 | tomorrow at midnight ⚠ | Sun 27/12 00:00; alternative 26/12 00:00 |
| 23 | day after tomorrow | Sun 27/12 09:00 |
| 24 | in 3 days ⚠ | Mon 28/12 09:00; alternative 22:00 |
| 25 | in a week ⚠ | Fri 1/1 09:00 |
| 26 | Monday 9am | Mon 28/12 09:00 |
| 27 | next Monday ⚠ | Mon 28/12 09:00; alternative 4/1 (Apple's reading) |
| 28 | Monday after next ⚠ | Mon 4/1 09:00 |
| 29 | Friday ⚠ | Fri 1/1 09:00 |
| 30 | this Friday ⚠ | Today; time has passed, ask |
| 31 | next Friday | Fri 1/1 09:00 |
| 32 | next Sunday ⚠ | Sun 3/1 09:00; alternative 27/12 |
| 33 | Wed evening | Wed 30/12 20:00 |
| 34 | this weekend ⚠ | Sat 26/12 09:00 |
| 35 | next weekend ⚠ | Sat 2/1 09:00 |
| 36 | early next week ⚠ | Mon 28/12 09:00 |
| 37 | next week ⚠ | Mon 28/12 09:00 |
| 38 | next month ⚠ | Fri 1/1 09:00; alternative 25/1 |
| 39 | end of the month | Thu 31/12 09:00 |
| 40 | on the 5th | Tue 5/1 09:00 |
| 41 | Dec 30 at 2pm | Wed 30/12 14:00 |
| 42 | 5/1 at 9am ⚠ | Tue 5/1 in Vietnam's region; 1 May in the US region |
| 43 | New Year's Eve 8pm | Thu 31/12 20:00 |
| 44 | every Monday morning | Weekly 09:00, from 28/12 |
| 45 | every day at 8am | Daily, from 26/12 |
| 46 | weekdays at 8:30 | Mon–Fri 08:30, from 28/12 |
| 47 | every other Friday ⚠ | Every 2 weeks 09:00, from 1/1 |
| 48 | 5th of every month | Monthly 09:00, from 5/1 |

## Several weekdays (from Friday 2026-12-25 22:00)

The first time is the first of the days to come. Monday to Friday together is `weekdays`, all seven `daily`.

| Phrase | Meaning |
|---|---|
| thứ 2 và thứ 4 hàng tuần | Mon, Wed 09:00, from 28/12 |
| mỗi thứ 2, 4, 6 | Mon, Wed, Fri 09:00, from 28/12 |
| thứ 2, thứ 4, thứ 6 hàng tuần 8h | Mon, Wed, Fri 08:00, from 28/12 |
| t2 t4 t6 hàng tuần | Mon, Wed, Fri 09:00, from 28/12 |
| thứ 3 và chủ nhật hàng tuần | Tue, Sun 09:00, from Sun 27/12 |
| mỗi thứ hai, tư, sáu | Mon, Wed, Fri 09:00, from 28/12 |
| mỗi tối thứ 3 và thứ 5 | Tue, Thu 20:00, from 29/12 |
| moi thu 2, 4, 6 (no accents) | Mon, Wed, Fri 09:00, from 28/12 |
| 12h đêm thứ 2 và thứ 4 hàng tuần | Tue, Thu 00:00, from 29/12 |
| mỗi thứ 2, 3, 4, 5, 6 | Mon–Fri 09:00, from 28/12 |
| every Monday and Wednesday | Mon, Wed 09:00, from 28/12 |
| every Mon, Wed and Fri at 9 | Mon, Wed, Fri 09:00, from 28/12 |
| Mondays and Thursdays | Mon, Thu 09:00, from 28/12 |
| thứ 2-4-6 hàng tuần | Mon, Wed, Fri 09:00, from 28/12 |
| mỗi thứ 2/4/6 | Mon, Wed, Fri 09:00, from 28/12 |
| thứ 3-5-7 hàng tuần 18h | Tue, Thu, Sat 18:00, from Sat 26/12 |
| mỗi thứ 3-5 | Tue, Thu 09:00, from 29/12 |
| every Mon/Wed/Fri, every Mon-Wed-Fri | Mon, Wed, Fri 09:00, from 28/12 |
| thứ 2-6 hàng tuần | Mon–Fri 09:00, from 28/12 |
| mỗi thứ 2-7 | Mon–Sat 09:00, from Sat 26/12 |
| thứ 3 đến thứ 5 hàng tuần | Tue, Wed, Thu 09:00, from 29/12 |
| every Monday through Friday | Mon–Fri 09:00, from 28/12 |
| T2-T6 và CN hàng tuần | Mon–Fri and Sun 09:00, from Sun 27/12 |
| mỗi thứ 2, 4, 6 lớp yoga | Mon, Wed, Fri 09:00, from 28/12 |
| mỗi thứ 2, 4 người trực | Mon 09:00; four people |
| mỗi thứ 2, 3 lớp | Mon 09:00; three classes |
| mỗi thứ 2, 5 nhân viên | Mon 09:00; five people |
| thứ 2, 7 tối hàng tuần | Mon 20:00, not Saturday |
| mỗi thứ 2, 4 19h | Mon, Wed 19:00, from 28/12 |
| mỗi T2-T6 7 tối | Mon–Fri 19:00, from 28/12 |
| mỗi thứ 2, 4h họp | Mon 16:00 |
| mỗi thứ 2 4 chiều | Mon 16:00 |
| thứ 2 và thứ 4 | Once, Mon 28/12 09:00 |
| mỗi thứ 2, 4, 6 trừ ngày lễ | Nothing |

Still read wrongly:

| Phrase | Read as |
|---|---|
| every other Monday and Wednesday; 2 tuần một lần thứ 2 và thứ 4 | Every other Monday |
| every Monday or Wednesday; thứ 2 hàng tuần và thứ 4 hàng tuần | Every Monday |
| mỗi thứ 2 8h và thứ 4 9h | Every Monday 08:00; a note has one reminder |
| mỗi thứ 2, 4 lớp yoga; mỗi thứ 2 và 4 đi bơi | Every Monday, as if the 4 counted something |
| mỗi thứ 2, 5 chiều; thứ 2, 7 tối hàng tuần | Every Monday, at 09:00 and 20:00: the hour after the comma is not read |
| mỗi thứ 2, 4-6 | Every Monday |
| cả thứ 2 lẫn thứ 4 hàng tuần | Once, on Monday |
| T2-T7 8h30, without "hàng tuần" | Once, on Monday |
| T2-T6 8h, CN 9h | Mon–Fri 08:00, but from Sunday |
| Mondays at 9 | Once, the next 9:00 |
| every other 5th at 9am | Once |
| trước 3 ngày nhắc tôi giỗ ông 10/3 âm; giỗ ông 10/3 âm, nhắc trước 3 ngày và 1 ngày | Without the early notice; with the first one only |
| Gym Mondays and Thursdays, without "on" or a time | Nothing |

## Every few days, and early notice (from Wednesday 2026-12-23 10:00)

| Phrase | Meaning |
|---|---|
| cách ngày 8h sáng; mỗi 2 ngày 8h sáng; every 2 days at 8am | Every other day 08:00, from 24/12 |
| tuoi cay 3 ngay 1 lan 7h | Every 3 days 07:00, from 24/12 |
| every second night at 9pm | Every other day 21:00, from 23/12 |
| water the plants tomorrow at 9am and then every other day | Every other day 09:00, from 24/12 |
| giỗ ông 10/3 âm lịch, nhắc trước 3 ngày | Fri 16/4 09:00, and 3 days before |
| thứ 2 hàng tuần 8h họp, nhắc trước 1 ngày | Every Monday 08:00, and a day before |
| 9h sáng mai họp, nhắc trước 2h | Thu 24/12 09:00, and 2 hours before |
| meeting tomorrow at 9am, remind me 30 minutes early | Thu 24/12 09:00, and 30 minutes before |
| nhắc tôi trước 3 giờ chiều mai | Thu 24/12 15:00 |
| 9h sáng mai họp nhắc mọi người đến trước 15 phút | Thu 24/12 09:00 |
| nhắc trước 5 ngày | Nothing: before what? |
| họp 9h sáng 30/12, nhắc trước 1 ngày 2 tiếng; … trước 1 ngày rưỡi | Nothing: only one length can be kept |
| họp 11h sáng nay, nhắc trước 2 tiếng | Wed 23/12 11:00: 09:00 is over |

## Complete or nothing (from Wednesday 2026-12-23 10:00)

| Phrase | Meaning |
|---|---|
| nhac toi 9h toi nay | Wed 23/12 21:00 |
| nhac toi toi nay goi me | Wed 23/12 20:00 |
| tu do toi nay ("từ đó tới nay") | Nothing |
| mai moi khach an 14h ("mai mời khách") | Thu 24/12 14:00 |
| ngay 5 thang sau | Tue 5/1 09:00 |
| 8h chiều | Wed 23/12 20:00 |
| 11h chiều mai | Thu 24/12 23:00 |
| rằm tháng 7 năm 2029 | 24/8/2029 09:00 |
| rằm tháng 5 nhuận | 7/7/2028 09:00, the next year that has this month |
| cuối tháng 3 năm 2028 | 31/3/2028 09:00 |
| cuối năm 2028 | 31/12/2028 09:00 |
| giao thừa năm 2028 | Nothing: the eve before that year, or the one that ends it |
| chín giờ ba mươi tối nay | Wed 23/12 21:30 |
| 7 giờ mười lăm tối nay | Wed 23/12 19:15 |
| 9 giờ ba người họp ⚠ | Thu 24/12 09:00; alternative tonight 21:00 |
| at nine thirty tomorrow ⚠ | Thu 24/12 09:30; alternative 21:30 |
| tháng sau ngày 20 9h | Wed 20/1 09:00 |
| tháng 3 ngày 5 14h | Fri 5/3 14:00 |
| 9 tối mai | Thu 24/12 21:00 |
| phòng 9 tối mai họp | Thu 24/12 20:00; 9 is the room |
| 9 tonight | Wed 23/12 21:00 |
| 9 tomorrow night | Thu 24/12 21:00 |
| dinner for 8 tonight | Wed 23/12 20:00; 8 people |
| take 2 tonight | Wed 23/12 20:00; rule 12 |
| call mum 9 tonight ⚠ | Wed 23/12 21:00; alternative 20:00 |
| remind me to take 5 tonight | Wed 23/12 20:00 |
| remind me at 9 or 10 tomorrow morning | Thu 24/12 09:00 |
| remind me at 7pm about Game 7 tomorrow night | Thu 24/12 19:00 |
| nhắc tôi bắt bus 7 sáng mai | Thu 24/12 07:00 |
| 7h tối đến 9h tối mai | Thu 24/12 19:00 |
| 10h tối đến 6h sáng mai | Wed 23/12 22:00 |
| mỗi ngày trừ chủ nhật 7h sáng | Nothing |
| every other night | Nothing: no time, and nobody asks |
| the 5th of every other month | Nothing: months cannot be every other |
| call Mum tomorrow at 9am, I work every other night | Thu 24/12 09:00: the day is its own, and words stand between the two |
| ngày 31 tháng sau, said on 31/1 | Nothing |
| thứ 2 tháng sau | Nothing |
| 9h năm sau | Nothing |
