#!/usr/bin/env perl
use strict;
use warnings;
use FindBin;
use POSIX qw(strftime);
chdir "$FindBin::Bin/.." or die "chdir: $!";
sub git {
    open my $fh, '-|', 'git', @_ or die "git: $!";
    local $/;
    my $out = <$fh> // '';
    close $fh or die "git @_ failed";
    return $out;
}
my @rows;
for my $path (sort split /\0/, git('ls-files', '-z')) {
    my $mode;
    if ($path =~ m{\A(?:FHEM/98_Xplot\.pm|lib/Xplot/(?!tests/).+\.pm|lib/Xplot/themes\.yaml|www/xplot/(?:navigation|xplot)\.js)\z}) {
        $mode = 'UPD';
    } elsif ($path =~ m{\Awww/xplot/(?:themes\.yaml|example_[^/]+\.xplot)\z}) {
        $mode = 'CRE';
    } else { next; }
    my $epoch = git('log', '-1', '--format=%ct', 'HEAD', '--', $path);
    chomp $epoch;
    die "Missing timestamp: $path" unless $epoch =~ /\A\d+\z/;
    my $size = git('cat-file', '-s', "HEAD:$path");
    chomp $size;
    die "Invalid size: $path" unless $size =~ /\A\d+\z/;
    push @rows, join(' ', $mode, strftime('%Y-%m-%d_%H:%M:%S', gmtime($epoch)), $size, $path);
}
die "No update files found" unless @rows;
print join("\n", @rows), "\n";
