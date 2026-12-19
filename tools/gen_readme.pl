#!/usr/bin/env perl
# tools/gen_readme.pl - generate README.md from lib/NepaliDateTime.pm POD
# Usage: perl tools/gen_readme.pl   (or: make readme)
use strict;
use warnings;
use utf8;

use ExtUtils::MakeMaker ();
use Pod::Markdown;

my $source  = 'lib/NepaliDateTime.pm';
my $target  = 'README.md';
my $version = MM->parse_version($source);
die "Could not parse \$VERSION from $source"
    unless defined $version && length $version && $version ne 'undef';

my $parser = Pod::Markdown->new(
    perldoc_url_prefix => 'https://metacpan.org/pod/',
);
my $markdown = '';
$parser->output_string(\$markdown);
$parser->parse_file($source);

my $badges = <<"BADGES";
[![Linux CI](https://github.com/sumanstats/NepaliDateTime/actions/workflows/ci-linux.yml/badge.svg)](https://github.com/sumanstats/NepaliDateTime/actions/workflows/ci-linux.yml)
[![macOS CI](https://github.com/sumanstats/NepaliDateTime/actions/workflows/ci-macos.yml/badge.svg)](https://github.com/sumanstats/NepaliDateTime/actions/workflows/ci-macos.yml)
[![Windows CI](https://github.com/sumanstats/NepaliDateTime/actions/workflows/ci-windows.yml/badge.svg)](https://github.com/sumanstats/NepaliDateTime/actions/workflows/ci-windows.yml)
[![CPAN version](https://img.shields.io/badge/CPAN-v$version-blue.svg)](https://metacpan.org/dist/NepaliDateTime)

BADGES

open my $fh, '>:encoding(UTF-8)', $target
    or die "Cannot write $target: $!";
print {$fh} $badges, $markdown;
close $fh or die "Cannot close $target: $!";

print "Generated $target from $source\n";
