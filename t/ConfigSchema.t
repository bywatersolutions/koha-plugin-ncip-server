#!/usr/bin/perl

use Modern::Perl;

use FindBin qw($Bin);
use File::Find;
use JSON::PP qw(decode_json);

use Test::More tests => 4;
use Test::NoWarnings;

# The configuration editor offers completions from config_schema.json, and
# check_configuration flags keys missing from it, so the schema must list
# every key the code reads

my $plugin_dir = "$Bin/../Koha/Plugin/Com/ByWaterSolutions";

sub read_text {
    my ($file) = @_;
    open my $fh, '<', $file or die "Can't read $file: $!";
    local $/;
    return <$fh>;
}

my $schema     = decode_json( read_text("$plugin_dir/NcipServer/config_schema.json") );
my $top_level  = $schema->{properties};
my $koha_block = $top_level->{koha}->{properties};

subtest 'every configuration key the code reads is in the schema' => sub {
    plan tests => 2;

    my $plugin_source  = read_text("$plugin_dir/NcipServer.pm");
    my %top_level_read = map { $_ => 1 } $plugin_source =~ /\bconfig->\{\s*(\w+)\s*\}/g;
    my %koha_read      = map { $_ => 1 } $plugin_source =~ /\bconfig->\{koha\}->\{\s*(\w+)\s*\}/g;

    # The handlers and ILS module get the koha block as their config
    find(
        {
            no_chdir => 1,
            wanted   => sub {
                return unless /\.(pm|inc|tt)$/;
                my $source = read_text($_);
                $koha_read{$_} = 1 for $source =~ /\bconfig\}?->\{\s*(\w+)\s*\}/g;
                $koha_read{$_} = 1 for $source =~ /\bconfig\.(\w+)/g;
            },
        },
        "$plugin_dir/NcipServer"
    );
    delete $koha_read{koha};

    is_deeply( [ grep { !$top_level->{$_} } sort keys %top_level_read ], [], 'top level keys are in the schema' );
    is_deeply( [ grep { !$koha_block->{$_} } sort keys %koha_read ],     [], 'koha block keys are in the schema' );
};

subtest 'every schema key has a description' => sub {
    plan tests => 1;

    my %properties = ( %$top_level, %$koha_block );
    is_deeply(
        [ grep { !$properties{$_}->{description} } sort keys %properties ], [],
        'no key is missing a description'
    );
};

subtest 'every schema key is documented in the README' => sub {
    plan tests => 1;

    my $readme = read_text("$Bin/../README.md");
    is_deeply(
        [ grep { $readme !~ /`\Q$_\E:?`/ } sort( keys %$top_level, keys %$koha_block ) ],
        [], 'no key is missing from the README'
    );
};
