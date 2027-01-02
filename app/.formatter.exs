# Used by "mix format"
[
  # StreamData の check all と gen all を、括弧なしの形のまま書式を整える
  import_deps: [:stream_data],
  inputs: ["{mix,.formatter}.exs", "{config,lib,test}/**/*.{ex,exs}"]
]
