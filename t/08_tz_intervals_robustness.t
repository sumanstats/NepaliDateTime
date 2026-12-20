#!/usr/bin/env perl
# t/08_tz_intervals_robustness.t – v0.06 tests for UTC/time zones,
# time-interval arithmetic, IEEE 754 microsecond rounding, operator symmetry,
# strict validation, and POD cleanliness.
use strict;
use warnings;
use utf8;
use FindBin;
use lib "$FindBin::Bin/../lib";
use Test2::V1 '-ipP';

use NepaliDateTime;
use NepaliDateTime::Date;
use NepaliDateTime::DateTime;
use NepaliDateTime::Data qw();

# ===========================================================================
# 1. UTC & time-zone handling across date/month/year/range boundaries
# ===========================================================================
subtest 'UTC/NST conversions across date, month, and year boundaries' => sub {
    # 01:00 NST on 1 Baishakh 2081 -> previous BS year (30 Chaitra 2080 19:15 UTC)
    my $new_year_nst = NepaliDateTime::DateTime->new(2081, 1, 1, 1, 0, 0);
    my $new_year_utc = $new_year_nst->clone()->set_time_zone('UTC');
    is($new_year_utc->isoformat(), '2080-12-30T19:15:00+00:00',
       'Baishakh 1 01:00 NST crosses back into Chaitra of previous BS year in UTC');
    ok($new_year_nst == $new_year_utc, 'NST and UTC across BS year boundary compare equal');
    is($new_year_nst - $new_year_utc, 0, 'interval between same instant across BS year boundary is 0');

    # Round-trip back to NST
    my $back = $new_year_utc->clone()->set_time_zone('NST');
    is($back->isoformat(), $new_year_nst->isoformat(), 'UTC -> NST round-trip across year boundary');

    # 32-day month boundary: 2081-02-32 23:00 UTC -> 2081-03-01 04:45 NST
    my $m32_utc = NepaliDateTime::DateTime->new(2081, 2, 32, 23, 0, 0)
                    ->replace(time_zone => 'UTC');
    my $m32_nst = $m32_utc->clone()->set_time_zone('NST');
    is($m32_nst->isoformat(), '2081-03-01T04:45:00+05:45',
       '32-day month end 23:00 UTC rolls into next month 04:45 NST');
    ok($m32_utc == $m32_nst, '32-day month boundary instants compare equal');

    # Failed set_time_zone at range boundary leaves object intact
    my $min = NepaliDateTime::DateTime->min();
    like(dies { $min->set_time_zone('UTC') }, qr/out of supported BS range/,
         'min->set_time_zone(UTC) croaks');
    is($min->isoformat(), '1975-01-01T00:00:00+05:45',
       'object unchanged after failed set_time_zone');

    my $max_utc = NepaliDateTime::DateTime->max()->replace(time_zone => 'UTC');
    like(dies { $max_utc->set_time_zone('NST') }, qr/out of supported BS range/,
         'max(UTC)->set_time_zone(NST) croaks');
    is($max_utc->isoformat(), '2100-12-30T23:59:59.999999+00:00',
       'UTC max object unchanged after failed set_time_zone');

    # to_ad_datetime vs to_timestamp consistency in both zones
    my $t = 1719249000;
    my $nst = NepaliDateTime::DateTime->from_timestamp($t);
    my $utc = NepaliDateTime::DateTime->from_timestamp($t, time_zone => 'UTC');
    my ($uy, $um, $ud, $uh, $umi, $us, $uus) = $utc->to_ad_datetime();
    is([$uy, $um, $ud, $uh, $umi, $us, $uus], [2024, 6, 24, 17, 10, 0, 0],
       'to_ad_datetime on UTC object returns UTC AD wall time');
    my ($ny, $nm, $nd, $nh, $nmi, $ns, $nus) = $nst->to_ad_datetime();
    is([$ny, $nm, $nd, $nh, $nmi, $ns, $nus], [2024, 6, 24, 22, 55, 0, 0],
       'to_ad_datetime on NST object returns NST AD wall time');
};

# ===========================================================================
# 2. replace(time_zone => ...) and unknown-key rejection
# ===========================================================================
subtest 'replace time_zone re-labelling and unknown keys' => sub {
    my $dt = NepaliDateTime::DateTime->new(2081, 3, 15, 10, 0, 0);
    my $relabelled = $dt->replace(time_zone => 'UTC');
    is($relabelled->isoformat(), '2081-03-15T10:00:00+00:00',
       'replace(time_zone => UTC) keeps wall time, changes zone');
    is($relabelled - $dt, 20700,
       're-labelled UTC 10:00 is 20700s (5h45m) later than NST 10:00');
    is($dt->tzname(), 'NST', 'original object unchanged');

    like(dies { $dt->replace(time_zone => 'EST') }, qr/time_zone/,
         'replace rejects invalid time_zone');
    like(dies { $dt->replace(hours => 5) }, qr/unknown field/,
         'DateTime->replace rejects unknown keys');
    like(dies { NepaliDateTime::Date->new(2081, 3, 15)->replace(days => 1) },
         qr/unknown field/, 'Date->replace rejects unknown keys');
};

# ===========================================================================
# 3. strptime ISO-8601 Z support and %z/%Z conflict detection
# ===========================================================================
subtest 'strptime Z designator and %z/%Z conflict checks' => sub {
    my $dt_z = NepaliDateTime::DateTime->strptime('2081-03-15T14:30:00Z', '%Y-%m-%dT%H:%M:%S%z');
    is($dt_z->isoformat(), '2081-03-15T14:30:00+00:00', '%z accepts ISO-8601 Z as UTC');
    ok($dt_z->is_utc(), 'Z produces UTC object');

    # Matching %z and %Z succeed
    my $ok1 = NepaliDateTime::DateTime->strptime('2081-03-15 14:30:00 +05:45 NST', '%Y-%m-%d %H:%M:%S %z %Z');
    is($ok1->tzname(), 'NST', 'matching +05:45 and NST succeeds');
    my $ok2 = NepaliDateTime::DateTime->strptime('2081-03-15 14:30:00 Z UTC', '%Y-%m-%d %H:%M:%S %z %Z');
    is($ok2->tzname(), 'UTC', 'matching Z and UTC succeeds');

    # Contradictory %z and %Z croak
    like(dies { NepaliDateTime::DateTime->strptime('2081-03-15 14:30:00 +05:45 UTC', '%Y-%m-%d %H:%M:%S %z %Z') },
         qr/conflicting time zone/, 'conflicting +05:45 and UTC croaks');
    like(dies { NepaliDateTime::DateTime->strptime('2081-03-15 14:30:00 +00:00 NST', '%Y-%m-%d %H:%M:%S %z %Z') },
         qr/conflicting time zone/, 'conflicting +00:00 and NST croaks');
    like(dies { NepaliDateTime::DateTime->strptime('2081-03-15 14:30:00 Z NST', '%Y-%m-%d %H:%M:%S %z %Z') },
         qr/conflicting time zone/, 'conflicting Z and NST croaks');
};

# ===========================================================================
# 4. Time-interval arithmetic, zone invariance, and microsecond precision
# ===========================================================================
subtest 'time intervals: zone invariance, microseconds, and variable BS months' => sub {
    my $a_nst = NepaliDateTime::DateTime->new(2081, 3, 15, 10, 0, 0, 800000);
    my $b_nst = NepaliDateTime::DateTime->new(2081, 3, 15, 10, 0, 1, 200000);
    ok(abs(($b_nst - $a_nst) - 0.4) < 1e-9, '0.4s across second boundary');
    ok(abs(($a_nst - $b_nst) + 0.4) < 1e-9, '-0.4s reversed');

    # Zone invariance of subtraction
    my $a_utc = $a_nst->clone()->set_time_zone('UTC');
    my $b_utc = $b_nst->clone()->set_time_zone('UTC');
    ok(abs(($b_utc - $a_nst) - 0.4) < 1e-9, 'UTC - NST interval matches NST - NST');
    ok(abs(($b_nst - $a_utc) - 0.4) < 1e-9, 'NST - UTC interval matches NST - NST');
    ok(abs(($b_utc - $a_utc) - 0.4) < 1e-9, 'UTC - UTC interval matches NST - NST');

    # Sorting mixed NST and UTC datetimes
    my $t1 = NepaliDateTime::DateTime->from_timestamp(1719249000, utc => 1);
    my $t2 = NepaliDateTime::DateTime->from_timestamp(1719249060);              # NST, +60s
    my $t3 = NepaliDateTime::DateTime->from_timestamp(1719249120, utc => 1);  # UTC, +120s
    my @sorted = sort { $a <=> $b } ($t3, $t1, $t2);
    is([map { $_->to_timestamp() } @sorted], [1719249000, 1719249060, 1719249120],
       'sort { $a <=> $b } orders mixed NST/UTC datetimes by instant');

    # Variable BS month-length intervals (BS 2081: Baishakh=31, Jestha=32, Asar=31, Poush=29)
    my $bai  = NepaliDateTime::DateTime->new(2081, 1, 1, 12, 0, 0);
    my $jes  = NepaliDateTime::DateTime->new(2081, 2, 1, 12, 0, 0);
    my $pou  = NepaliDateTime::DateTime->new(2081, 9, 1, 12, 0, 0);
    is($bai->add_months(1) - $bai, 31 * 86400, '31-day BS month interval = 31*86400s');
    is($jes->add_months(1) - $jes, 32 * 86400, '32-day BS month interval = 32*86400s');
    is($pou->add_months(1) - $pou, 29 * 86400, '29-day BS month interval = 29*86400s');

    # Fractional add_minutes / add_hours
    my $base = NepaliDateTime::DateTime->new(2081, 3, 15, 10, 0, 0);
    is($base->add_hours(0.5) - $base, 1800, 'add_hours(0.5) = 1800s');
    is($base->add_minutes(1.5) - $base, 90, 'add_minutes(1.5) = 90s');
};

# ===========================================================================
# 5. IEEE 754 microsecond rounding & carry in from_timestamp / add_seconds
# ===========================================================================
subtest 'IEEE 754 microsecond rounding and carry' => sub {
    # Values notorious for binary float representation (x.29 -> .2899999...)
    is(NepaliDateTime::DateTime->from_timestamp(1719249000.29)->microsecond(), 290000,
       'from_timestamp(.29) rounds to 290000 us (not 289999)');
    is(NepaliDateTime::DateTime->from_timestamp(1719249000.14)->microsecond(), 140000,
       'from_timestamp(.14) rounds to 140000 us');
    is(NepaliDateTime::DateTime->from_timestamp(1719249000.07)->microsecond(), 70000,
       'from_timestamp(.07) rounds to 70000 us');

    # Rounding up to 1_000_000 carries cleanly into next second
    my $carry = NepaliDateTime::DateTime->from_timestamp(1719249000.9999999, utc => 1);
    is($carry->isoformat(), '2081-03-10T17:10:01+00:00',
       'from_timestamp(.9999999) carries cleanly into next second');

    my $dt = NepaliDateTime::DateTime->new(2081, 3, 15, 10, 0, 0);
    is($dt->add_seconds(0.29)->microsecond(), 290000,
       'add_seconds(0.29) gives 290000 us');
    is($dt->add_seconds(-0.07)->time_string(), '09:59:59.930000',
       'add_seconds(-0.07) gives 930000 us');
    is($dt->add_seconds(0.9999999)->time_string(), '10:00:01',
       'add_seconds(0.9999999) carries cleanly into next second');
};

# ===========================================================================
# 6. Mixed Date/DateTime comparison symmetry and non-object comparisons
# ===========================================================================
subtest 'mixed Date/DateTime comparisons croak symmetrically' => sub {
    my $d  = NepaliDateTime::Date->new(2081, 3, 15);
    my $dt = NepaliDateTime::DateTime->new(2081, 3, 15, 14, 30, 0);

    for my $op (qw(== != < <= > >= <=>)) {
        ok(dies { eval "\$d $op \$dt"  or die $@ if $@; my $r = eval "\$d $op \$dt";  die $@ if $@ },
           "Date $op DateTime dies");
        ok(dies { my $r = eval "\$dt $op \$d";  die $@ if $@ },
           "DateTime $op Date dies");
    }

    ok(dies { my $x = ($d == 5) },     'Date == number dies');
    ok(dies { my $x = (5 < $d) },      'number < Date dies');
    ok(dies { my $x = ($dt == 5) },    'DateTime == number dies');
    ok(dies { my $x = (5 < $dt) },     'number < DateTime dies');
};

# ===========================================================================
# 7. Strict input validation (zero warnings)
# ===========================================================================
subtest 'strict validation without warnings' => sub {
    my $warnings = '';
    local $SIG{__WARN__} = sub { $warnings .= $_[0] };

    # Invalid Gregorian dates in from_ad / from_ad_datetime
    ok(dies { NepaliDateTime::Date->from_ad(2023, 2, 29) }, 'non-leap Feb 29 rejected');
    ok(dies { NepaliDateTime::Date->from_ad(2024, 2, 30) }, 'Feb 30 rejected');
    ok(dies { NepaliDateTime::Date->from_ad(2024, 4, 31) }, 'Apr 31 rejected');
    ok(dies { NepaliDateTime::Date->from_ad(2024, 13, 1) }, 'month 13 rejected');
    ok(dies { NepaliDateTime::Date->from_ad(2024, 0, 15) }, 'month 0 rejected');
    ok(dies { NepaliDateTime::Date->from_ad(2024, 2, 0) },  'day 0 rejected');
    ok(dies { NepaliDateTime::Date->from_ad(2024, 2, 15.5) }, 'fractional AD day rejected');
    ok(dies { NepaliDateTime::Date->from_ad(undef, 1, 1) }, 'undef AD year rejected');
    ok(dies { NepaliDateTime::DateTime->from_ad_datetime(2023, 2, 29, 12, 0, 0) },
       'from_ad_datetime rejects invalid AD date');
    # Valid leap day works
    is(NepaliDateTime::Date->from_ad(2024, 2, 29)->to_ad_string(), '2024-02-29',
       'leap day 2024-02-29 round-trips cleanly');

    # Non-numeric / undef arguments
    my $d  = NepaliDateTime::Date->new(2081, 3, 15);
    my $dt = NepaliDateTime::DateTime->new(2081, 3, 15, 10, 0, 0);
    ok(dies { NepaliDateTime::Date->new(2081, 3, 'abc') },     'non-numeric day dies');
    ok(dies { NepaliDateTime::Date->new(2081, 3, '15abc') },   'trailing-garbage day dies');
    ok(dies { $d + 'abc' },                                    'date + non-numeric dies');
    ok(dies { $dt->add_minutes(undef) },                       'add_minutes(undef) dies');
    ok(dies { $dt->add_hours(undef) },                         'add_hours(undef) dies');
    ok(dies { $dt->add_seconds('abc') },                       'add_seconds(abc) dies');
    ok(dies { NepaliDateTime::Date->from_ordinal(1.5) },       'from_ordinal(1.5) dies');
    ok(dies { NepaliDateTime::Date->from_ordinal(undef) },     'from_ordinal(undef) dies');
    ok(dies { NepaliDateTime::Date->from_timestamp(undef) },   'from_timestamp(undef) dies');
    ok(dies { NepaliDateTime::Date->from_timestamp('abc') },   'from_timestamp(abc) dies');
    ok(dies { NepaliDateTime::DateTime->from_timestamp('abc') }, 'DateTime from_timestamp(abc) dies');

    # Trailing newline rejection in from_iso and strptime
    ok(dies { NepaliDateTime::Date->from_iso("2081-03-15\n") }, 'from_iso rejects trailing newline');
    ok(dies { NepaliDateTime::Date->from_iso(undef) },          'from_iso(undef) dies');
    ok(dies { NepaliDateTime::Date->strptime("2081-03-15\n", '%Y-%m-%d') },
       'strptime rejects trailing newline');
    ok(dies { NepaliDateTime::Date->strptime(undef, '%Y-%m-%d') }, 'strptime(undef, ...) dies');

    # Weekday helper validation
    ok(dies { $d->nth_weekday_of_month(0, 6) },  'nth_weekday_of_month n=0 dies');
    ok(dies { $d->nth_weekday_of_month(1, 7) },  'nth_weekday_of_month weekday=7 dies');
    ok(dies { $d->last_weekday_of_month(-1) },   'last_weekday_of_month weekday=-1 dies');
    ok(dies { $d->next_weekday(7) },             'next_weekday weekday=7 dies');
    ok(dies { $d->prev_weekday(undef) },         'prev_weekday undef dies');

    # is_valid / days_in_month_for without warnings
    ok(!NepaliDateTime::Date->is_valid(undef, 3, 15),   'is_valid(undef) false');
    ok(!NepaliDateTime::Date->is_valid(2081, 'abc', 1), 'is_valid(abc) false');
    ok(dies { NepaliDateTime::Date->days_in_month_for(undef, 3) }, 'days_in_month_for(undef) dies');

    is($warnings, '', 'zero warnings emitted during all validation checks');
};

# ===========================================================================
# 8. POD cleanliness check (Pod::Checker)
# ===========================================================================
subtest 'POD syntax and internal links check' => sub {
    require Pod::Checker;
    for my $mod (qw(
        lib/NepaliDateTime.pm
        lib/NepaliDateTime/Data.pm
        lib/NepaliDateTime/Date.pm
        lib/NepaliDateTime/DateTime.pm
    )) {
        my $path = "$FindBin::Bin/../$mod";
        my $err_out = '';
        open my $efh, '>', \$err_out or die $!;
        my $checker = Pod::Checker->new(-warnings => 1);
        $checker->parse_from_file($path, $efh);
        close $efh;
        is($checker->num_errors(),   0, "$mod has 0 POD errors" . ($err_out ? " ($err_out)" : ''));
        is($checker->num_warnings(), 0, "$mod has 0 POD warnings" . ($err_out ? " ($err_out)" : ''));
    }
};

# ===========================================================================
# 9. Published & independently verified UTC/NST examples (vs Time::Local)
# ===========================================================================
subtest 'Published historical UTC/NST examples verified against Time::Local' => sub {
    require Time::Local;

    my @cases = (
        # [label, ad_y, ad_m, ad_d, utc_h, utc_m, utc_s, exp_nst_iso, exp_utc_iso, exp_nst_wday]
        [
            'BS 1975-01-01 reference anchor (pre-1970, AD 1918-04-13 NST)',
            1918, 4, 12, 18, 15, 0,
            '1975-01-01T00:00:00+05:45', undef, 'Saturday',
        ],
        [
            'Unix epoch 0 (1970-01-01T00:00:00Z = BS 2026-09-17)',
            1970, 1, 1, 0, 0, 0,
            '2026-09-17T05:45:00+05:45', '2026-09-17T00:00:00+00:00', 'Thursday',
        ],
        [
            'NST adoption date (1986-01-01T00:00:00Z = BS 2042-09-17)',
            1986, 1, 1, 0, 0, 0,
            '2042-09-17T05:45:00+05:45', '2042-09-17T00:00:00+00:00', 'Wednesday',
        ],
        [
            'Y2K midnight NST (1999-12-31T18:15:00Z = 2000-01-01T00:00:00+05:45)',
            1999, 12, 31, 18, 15, 0,
            '2056-09-17T00:00:00+05:45', '2056-09-16T18:15:00+00:00', 'Saturday',
        ],
        [
            'Y2K midnight UTC (2000-01-01T00:00:00Z)',
            2000, 1, 1, 0, 0, 0,
            '2056-09-17T05:45:00+05:45', '2056-09-17T00:00:00+00:00', 'Saturday',
        ],
        [
            'Century leap day AD 2000-02-29T18:15:00Z -> AD 2000-03-01 NST',
            2000, 2, 29, 18, 15, 0,
            '2056-11-18T00:00:00+05:45', '2056-11-17T18:15:00+00:00', 'Wednesday',
        ],
        [
            '2015 Gorkha earthquake (USGS 2015-04-25T06:11:25Z = 12 Baishakh 2072 11:56:25 NST)',
            2015, 4, 25, 6, 11, 25,
            '2072-01-12T11:56:25+05:45', '2072-01-12T06:11:25+00:00', 'Saturday',
        ],
        [
            'Leap day AD 2024-02-29T18:15:00Z -> AD 2024-03-01 NST',
            2024, 2, 29, 18, 15, 0,
            '2080-11-18T00:00:00+05:45', '2080-11-17T18:15:00+00:00', 'Friday',
        ],
        [
            '32-bit signed time_t max 2^31-1 (2038-01-19T03:14:07Z)',
            2038, 1, 19, 3, 14, 7,
            '2094-10-06T08:59:07+05:45', '2094-10-06T03:14:07+00:00', 'Tuesday',
        ],
        [
            'Post-2038 2^31 (2038-01-19T03:14:08Z)',
            2038, 1, 19, 3, 14, 8,
            '2094-10-06T08:59:08+05:45', '2094-10-06T03:14:08+00:00', 'Tuesday',
        ],
        [
            'BS 2100 max day (AD 2044-04-12T00:00:00Z, post-2038)',
            2044, 4, 12, 0, 0, 0,
            '2100-12-30T05:45:00+05:45', '2100-12-30T00:00:00+00:00', 'Tuesday',
        ],
    );

    for my $c (@cases) {
        my ($label, $ay, $am, $ad, $uh, $um, $us, $exp_nst, $exp_utc, $exp_wd) = @$c;
        my $epoch = Time::Local::timegm_modern($us, $um, $uh, $ad, $am - 1, $ay);
        my $nst   = NepaliDateTime::DateTime->from_timestamp($epoch);
        is($nst->isoformat(),    $exp_nst, "$label: NST isoformat");
        is($nst->day_name(),     $exp_wd,  "$label: NST weekday");
        is($nst->to_timestamp(), $epoch,   "$label: NST to_timestamp == timegm_modern");
        is(NepaliDateTime::Date->from_timestamp($epoch)->isoformat(),
           $nst->date()->isoformat(),      "$label: Date->from_timestamp agrees with DateTime NST");

        if (defined $exp_utc) {
            my $utc = NepaliDateTime::DateTime->from_timestamp($epoch, utc => 1);
            is($utc->isoformat(),    $exp_utc, "$label: UTC isoformat");
            is($utc->to_timestamp(), $epoch,   "$label: UTC to_timestamp == timegm_modern");
            is([$utc->to_ad_datetime()], [$ay, $am, $ad, $uh, $um, $us, 0],
               "$label: UTC to_ad_datetime matches input AD UTC");
            ok($nst == $utc,         "$label: NST == UTC instant equality");
            is($nst - $utc, 0,       "$label: NST - UTC == 0");
            is($nst->clone()->set_time_zone('UTC')->isoformat(), $exp_utc,
               "$label: NST->set_time_zone('UTC') matches");
            is($utc->clone()->set_time_zone('NST')->isoformat(), $exp_nst,
               "$label: UTC->set_time_zone('NST') matches");
        }
    }
};

# ===========================================================================
# 10. 126-year (BS 1975..2100) pure-Perl epoch sweep vs Time::Local
# ===========================================================================
subtest '126-year BS 1975..2100 pure-Perl epoch sweep vs Time::Local' => sub {
    require Time::Local;

    my $checked = 0;
    my $errors  = 0;
    for my $y (1975 .. 2100) {
        my $last_day = NepaliDateTime::Date->days_in_month_for($y, 12);
        for my $d (NepaliDateTime::Date->new($y, 1, 1),
                   NepaliDateTime::Date->new($y, 12, $last_day)) {
            my $dt_nst = NepaliDateTime::DateTime->combine($d, 12, 34, 56);
            my $ts     = $dt_nst->to_timestamp();
            my $rt_nst = NepaliDateTime::DateTime->from_timestamp($ts);
            my ($ay, $am, $ad, $ah, $ami, $as) = $dt_nst->to_ad_datetime();
            my $oracle = Time::Local::timegm_modern($as, $ami, $ah, $ad, $am - 1, $ay) - 20700;

            $errors++ unless $ts == $oracle
                          && $rt_nst == $dt_nst
                          && $rt_nst->isoformat() eq $dt_nst->isoformat();

            # Also verify UTC round-trip for every date in the 126-year span
            my $dt_utc = $dt_nst->clone()->set_time_zone('UTC');
            my $rt_utc = NepaliDateTime::DateTime->from_timestamp($ts, time_zone => 'UTC');
            $errors++ unless $rt_utc == $dt_nst
                          && $rt_utc->isoformat() eq $dt_utc->isoformat()
                          && $rt_utc->to_timestamp() == $ts;

            # Verify Date->from_timestamp() rollover at 18:14:59Z vs 18:15:00Z
            if ($y > 1975 && $y < 2100 && $d->month == 1 && $d->day == 1) {
                my $nst_mid = NepaliDateTime::DateTime->combine($d, 0, 0, 0)->to_timestamp();
                my $before  = NepaliDateTime::Date->from_timestamp($nst_mid - 1);
                my $at      = NepaliDateTime::Date->from_timestamp($nst_mid);
                $errors++ unless $before->isoformat() eq $d->add_days(-1)->isoformat()
                              && $at->isoformat() eq $d->isoformat();
            }
            $checked++;
        }
    }
    is($checked, 252, 'checked start & end of all 126 BS years (1975..2100)');
    is($errors,    0, 'zero mismatches across all 126 years in NST and UTC');
};

# ===========================================================================
# 11. Precision boundary, negative/sub-second, ENV{TZ}, atomicity & round-trips
# ===========================================================================
subtest 'Precision boundary, negative fractional, ENV{TZ}, and atomicity edge cases' => sub {
    # Exact second boundaries around epoch 0 and NST midnight
    my @boundary_checks = (
        [-86401, 'UTC', '2026-09-15T23:59:59+00:00'],
        [-86400, 'UTC', '2026-09-16T00:00:00+00:00'],
        [-1,     'UTC', '2026-09-16T23:59:59+00:00'],
        [0,      'UTC', '2026-09-17T00:00:00+00:00'],
        [86399,  'UTC', '2026-09-17T23:59:59+00:00'],
        [86400,  'UTC', '2026-09-18T00:00:00+00:00'],
        [-20701, 'NST', '2026-09-16T23:59:59+05:45'],
        [-20700, 'NST', '2026-09-17T00:00:00+05:45'],
        [-20699, 'NST', '2026-09-17T00:00:01+05:45'],
    );
    for my $bc (@boundary_checks) {
        my ($ep, $tz, $exp) = @$bc;
        my $dt = NepaliDateTime::DateTime->from_timestamp($ep, time_zone => $tz);
        is($dt->isoformat(),    $exp, "boundary epoch $ep ($tz)");
        is($dt->to_timestamp(), $ep,  "boundary epoch $ep ($tz) round-trip");
    }

    # Sub-second microsecond rounding & carry on negative & positive boundaries
    is(NepaliDateTime::DateTime->from_timestamp(-0.0000004, utc => 1)->isoformat(),
       '2026-09-17T00:00:00+00:00', '-0.0000004 carries to epoch 0');
    is(NepaliDateTime::DateTime->from_timestamp(-0.0000006, utc => 1)->isoformat(),
       '2026-09-16T23:59:59.999999+00:00', '-0.0000006 stays at -1s + 999999us');
    is(NepaliDateTime::DateTime->from_timestamp(-86400.0000001, utc => 1)->isoformat(),
       '2026-09-16T00:00:00+00:00', '-86400.0000001 carries across negative day boundary');
    is(NepaliDateTime::DateTime->from_timestamp(-20700.0000001)->isoformat(),
       '2026-09-17T00:00:00+05:45', '-20700.0000001 carries across NST midnight');
    is(NepaliDateTime::DateTime->from_timestamp(-0.25, utc => 1)->isoformat(),
       '2026-09-16T23:59:59.750000+00:00', '-0.25 UTC');
    is(NepaliDateTime::DateTime->from_timestamp(-0.25, utc => 1)->to_timestamp(),
       -0.25, '-0.25 UTC round-trip');

    # IEEE 754 tricky fractional seconds (positive & negative)
    is(NepaliDateTime::DateTime->from_timestamp(0.29,  utc => 1)->microsecond(), 290000, '+0.29 -> 290000us');
    is(NepaliDateTime::DateTime->from_timestamp(-0.29, utc => 1)->microsecond(), 710000, '-0.29 -> 710000us');
    is(NepaliDateTime::DateTime->from_timestamp(0.57,  utc => 1)->microsecond(), 570000, '+0.57 -> 570000us');
    is(NepaliDateTime::DateTime->from_timestamp(-0.57, utc => 1)->microsecond(), 430000, '-0.57 -> 430000us');

    # Out-of-range epochs just outside BS 1975..2100 in both NST and UTC
    my $min_nst_ep = NepaliDateTime::DateTime->min()->to_timestamp();
    my $max_nst_ep = NepaliDateTime::DateTime->max()->to_timestamp();
    ok(dies { NepaliDateTime::DateTime->from_timestamp($min_nst_ep - 1) },
       '1 second before min BS in NST dies');
    ok(dies { NepaliDateTime::DateTime->from_timestamp($min_nst_ep, utc => 1) },
       'min BS NST midnight expressed in UTC (1974-12-..) dies');
    ok(dies { NepaliDateTime::DateTime->from_timestamp(int($max_nst_ep) + 1) },
       '1 second after max BS in NST dies');
    ok(dies { NepaliDateTime::DateTime->from_timestamp(int($max_nst_ep) + 20701, utc => 1) },
       '1 second after max BS in UTC dies');
    ok(dies { NepaliDateTime::Date->from_timestamp($min_nst_ep - 1) },
       'Date->from_timestamp before min BS dies');
    ok(dies { NepaliDateTime::Date->from_timestamp(int($max_nst_ep) + 1) },
       'Date->from_timestamp after max BS dies');

    # Process ENV{TZ} independence
    my $t = 1719650700; # 2024-06-29T08:45:00Z = 2024-06-29T14:30:00+05:45 (BS 2081-03-15)
    for my $tz ('UTC', 'America/New_York', 'Asia/Kathmandu', 'Pacific/Auckland') {
        local $ENV{TZ} = $tz;
        is(NepaliDateTime::DateTime->from_timestamp($t)->isoformat(),
           '2081-03-15T14:30:00+05:45', "NST ignores ENV{TZ}=$tz");
        is(NepaliDateTime::DateTime->from_timestamp($t, time_zone => 'UTC')->isoformat(),
           '2081-03-15T08:45:00+00:00', "UTC ignores ENV{TZ}=$tz");
        is(NepaliDateTime::Date->from_timestamp($t)->isoformat(),
           '2081-03-15', "Date->from_timestamp ignores ENV{TZ}=$tz");
    }

    # set_time_zone out-of-range atomicity (object unchanged on croak)
    my $at_min = NepaliDateTime::DateTime->min();
    ok(dies { $at_min->set_time_zone('UTC') }, 'min NST -> UTC out of BS range dies');
    is($at_min->isoformat(), '1975-01-01T00:00:00+05:45', 'min object unchanged after failed set_time_zone');

    my $near_max_utc = NepaliDateTime::DateTime->new(2100, 12, 30, 20, 0, 0)->replace(time_zone => 'UTC');
    ok(dies { $near_max_utc->set_time_zone('NST') }, '2100-12-30T20:00 UTC -> NST out of BS range dies');
    is($near_max_utc->isoformat(), '2100-12-30T20:00:00+00:00', 'near-max UTC object unchanged after failed set_time_zone');

    # strftime <-> strptime zone round-trips
    my $src_nst = NepaliDateTime::DateTime->new(2081, 3, 15, 2, 0, 0, 123456);
    my $src_utc = $src_nst->clone()->set_time_zone('UTC');
    my $fmt = '%Y-%m-%dT%H:%M:%S.%f%z %Z';
    my $rt_nst = NepaliDateTime::DateTime->strptime($src_nst->strftime($fmt), $fmt);
    my $rt_utc = NepaliDateTime::DateTime->strptime($src_utc->strftime($fmt), $fmt);
    ok($rt_nst == $src_nst && $rt_nst->tzname eq 'NST', 'NST strftime/strptime round-trip preserves instant & zone');
    ok($rt_utc == $src_utc && $rt_utc->tzname eq 'UTC', 'UTC strftime/strptime round-trip preserves instant & zone');
    ok($rt_nst == $rt_utc, 'round-tripped NST and UTC compare equal');
};

# ===========================================================================
# 12. Exhaustive from_timestamp option & input validation (zero warnings)
# ===========================================================================
subtest 'Exhaustive from_timestamp option and input validation' => sub {
    my $warnings = '';
    local $SIG{__WARN__} = sub { $warnings .= join('', @_) };

    # Valid option combinations
    is(NepaliDateTime::DateTime->from_timestamp(0)->tzname(),                        'NST', 'default -> NST');
    is(NepaliDateTime::DateTime->from_timestamp(0, utc => 1)->tzname(),              'UTC', 'utc => 1 -> UTC');
    is(NepaliDateTime::DateTime->from_timestamp(0, utc => 0)->tzname(),              'NST', 'utc => 0 -> NST');
    is(NepaliDateTime::DateTime->from_timestamp(0, utc => undef)->tzname(),          'NST', 'utc => undef -> NST');
    is(NepaliDateTime::DateTime->from_timestamp(0, time_zone => 'UTC')->tzname(),    'UTC', 'time_zone => UTC');
    is(NepaliDateTime::DateTime->from_timestamp(0, time_zone => 'NST')->tzname(),    'NST', 'time_zone => NST');
    is(NepaliDateTime::DateTime->from_timestamp(0, utc => 1, time_zone => 'UTC')->tzname(), 'UTC', 'agreeing UTC');
    is(NepaliDateTime::DateTime->from_timestamp(0, utc => 0, time_zone => 'NST')->tzname(), 'NST', 'agreeing NST');

    # Conflicting options
    ok(dies { NepaliDateTime::DateTime->from_timestamp(0, utc => 1, time_zone => 'NST') },
       'conflicting utc => 1 and time_zone => NST dies');
    ok(dies { NepaliDateTime::DateTime->from_timestamp(0, utc => 0, time_zone => 'UTC') },
       'conflicting utc => 0 and time_zone => UTC dies');
    ok(dies { NepaliDateTime::DateTime->from_timestamp(0, utc => undef, time_zone => 'UTC') },
       'conflicting utc => undef and time_zone => UTC dies');

    # Unknown option keys & malformed option lists
    for my $bad_key (qw(tz zone timezone UTC offset)) {
        ok(dies { NepaliDateTime::DateTime->from_timestamp(0, $bad_key => 'UTC') },
           "unknown option '$bad_key' dies");
    }
    ok(dies { NepaliDateTime::DateTime->from_timestamp(0, 'utc') },
       'odd-length option list (1 arg) dies');
    ok(dies { NepaliDateTime::DateTime->from_timestamp(0, utc => 1, 'time_zone') },
       'odd-length option list (3 args) dies');

    # Invalid time_zone values
    for my $bad_tz (undef, '', 'utc', 'nst', 'Asia/Kathmandu', '+05:45', 'GMT', 0) {
        my $label = defined $bad_tz ? "'$bad_tz'" : 'undef';
        ok(dies { NepaliDateTime::DateTime->from_timestamp(0, time_zone => $bad_tz) },
           "invalid time_zone => $label dies");
    }

    # Invalid epoch values
    for my $bad_ep (undef, '', 'abc', 'NaN', 'Inf', '-Inf') {
        my $label = defined $bad_ep ? "'$bad_ep'" : 'undef';
        ok(dies { NepaliDateTime::DateTime->from_timestamp($bad_ep) },
           "DateTime->from_timestamp($label) dies");
        ok(dies { NepaliDateTime::Date->from_timestamp($bad_ep) },
           "Date->from_timestamp($label) dies");
    }

    is($warnings, '', 'zero warnings emitted during all from_timestamp validation checks');
};

done_testing();
