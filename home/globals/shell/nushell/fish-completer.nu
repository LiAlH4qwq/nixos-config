let fish_completer = {|place|
    let command = ($place.command
        | str replace --all '\' '\\'
        | str replace --all "'" "\\'"
        | str join ' ')
    fish --command $"complete '--do-complete=($command)'"
    | from tsv --flexible --noheaders --no-infer
    | rename value description
    | update value {|row|
      let value = $row.value
      let need_quote = ['\' ',' '[' ']' '(' ')' ' ' '\t' "'" '"' "`"] | any {$in in $value}
      if ($need_quote and ($value | path exists)) {
        let expanded_path = if ($value starts-with ~) {$value | path expand --no-symlink} else {$value}
        $'"($expanded_path | str replace --all "\"" "\\\"")"'
      } else {$value}
    }
}
$env.config.completions.external = {
    enable: true
    max_results: 100
    completer: $fish_completer
}