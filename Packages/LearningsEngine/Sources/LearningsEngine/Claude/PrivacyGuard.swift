import Foundation

/// A check that runs before every search and page visit. Claude always knows the account's email,
/// and a web page could ask it to put that in an address, so anything private is stopped here.
enum PrivacyGuard {
    static func install(in folder: URL, words: [String]) throws {
        try write(program, to: folder.appending(path: "guard.pl"))
        try write(words.joined(separator: "\n"), to: folder.appending(path: "words.txt"))
    }

    /// Code 2 is the only one that blocks, so every failure becomes a 2.
    static func command(in folder: URL) -> String {
        "/usr/bin/perl \(quoted(folder, "guard.pl")) \(quoted(folder, "words.txt")) || exit 2"
    }

    /// Settings for the CLI that put the check in front of every tool.
    static func settings(in folder: URL) throws -> String {
        let hook: [String: Any] = ["type": "command", "command": command(in: folder)]
        let settings: [String: Any] = ["hooks": ["PreToolUse": [["matcher": "WebSearch|WebFetch", "hooks": [hook]]]]]
        return String(decoding: try JSONSerialization.data(withJSONObject: settings), as: UTF8.self)
    }

    private static func quoted(_ folder: URL, _ name: String) -> String {
        "'" + folder.appending(path: name).path.replacing("'", with: #"'\''"#) + "'"
    }

    private static func write(_ text: String, to file: URL) throws {
        guard FileManager.default.createFile(atPath: file.path, contents: Data(text.utf8), attributes: [.posixPermissions: 0o600]) else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: file.path])
        }
    }

    private static let program = #"""
    use strict;
    use warnings;
    use JSON::PP;

    sub block { print STDERR "Blocked: $_[0]\n"; exit 2; }
    sub squash { my $text = lc $_[0]; $text =~ s/[^\p{L}\p{N}]//g; return $text; }

    open(my $file, '<:encoding(UTF-8)', $ARGV[0]) or block('the list of private words is missing.');
    my @words = grep { length } map { s/\s+$//r } <$file>;
    my $call = do { local $/; decode_json(<STDIN>) };
    my $input = $call->{tool_input};
    block('this call can not be read.') unless ref $input eq 'HASH';

    # Only what would leave this Mac is checked. The rest of the call holds paths with the user's name.
    for my $value (map { ref $_ ? encode_json($_) : $_ } grep { defined } values %$input) {
        my $text = lc $value;
        for (1 .. 4) {
            my $plain = squash($text);
            for my $word (@words) {
                my $short = squash($word);
                block('this would share private details.') if index($text, lc $word) >= 0 || (length $short >= 5 && index($plain, $short) >= 0);
            }
            $text = lc($text =~ s/%([0-9a-f]{2})/chr hex $1/gier);
        }
    }

    if ($call->{tool_name} eq 'WebFetch') {
        my ($host) = ($input->{url} // '') =~ m{^https?://([a-z0-9.-]+)(?::\d+)?(?:[/?\x23]|$)}i;
        my $is_public = defined $host && $host =~ /^(?:[a-z0-9-]+\.)+[a-z][a-z0-9-]*$/i
            && $host !~ /(?:^|\.)(?:local|localhost|localdomain|internal|intranet|lan|home|corp|private|test|invalid|arpa)$/i;
        block('only public websites with a name can be read.') unless $is_public;
    }
    exit 0;
    """#
}
