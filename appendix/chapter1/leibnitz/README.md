

# The art of prompting

In April 2026, I conducted a test in which I fed four different prompts to the three well-known language models from Anthropic. I used the REST API for this, and the relevant lines of code can be found in this folder.

**The language models (April 2026):**

- claude-haiku-4-5-20251001
- claude-sonnet-4-6
- claude-opus-4-6

**The prompts (summarized):**

| Factorial                                                    | Subnettting                                                  | Leibnitz (URL)                                               | Leibnitz (Full)                                              |
| ------------------------------------------------------------ | ------------------------------------------------------------ | ------------------------------------------------------------ | ------------------------------------------------------------ |
| Create a simple PowerShell function that calculates the factorial of a given value. Output: Code only. | Write a single PowerShell advanced function with [CmdletBinding()] that ouputs all IPv4 adresses in a given subnet and subnet mask. | Summarize the source in 500-1000 words. Source: https://gutenberg.org/cache/epub/17641/pg17641.txt | Same task. This time, I copied the entire text of the book into the prompt and uploaded it that way. |
| [The full prompt](prompt1_Factorial.txt)                     | [The full prompt](prompt2_Subnetting.txt)                    | [The full prompt](prompt3_Leibnitz.txt)                      | [The full prompt](prompt4_LeibnitzBook.txt)                  |
| [Haiku's response](A1-Factorial-Anthropic-Haiku.md), [Sonnet's response](B1-Factorial-Anthropic-Sonnet.md), [Opus' resonse](C1-Factorial-Anthropic-Opus.md) | [Haiku's response](A2-Subnetting-Anthropic-Haiku.md), [Sonnet's response](B2-Subnetting-Anthropic-Sonnet.md), [Opus' resonse](C2-Subnetting-Anthropic-Opus.md) | [Haiku's response](A3-Leibnitz-Anthropic-Haiku.md), [Sonnet's response](B3-Leibnitz-Anthropic-Sonnet.md), [Opus' resonse](C3-Leibnitz-Anthropic-Opus.md) | [Haiku's response](A4-Leibnitz-Anthropic-Haiku.md), [Sonnet's response](B4-Leibnitz-Anthropic-Sonnet.md), [Opus' resonse](C4-Leibnitz-Anthropic-Opus.md) |

It's worth taking a look at the full set of prompts. The results are very revealing. One of the key findings is that including the full text in the prompt significantly increases the cost. You pay per token ...



## about_Leibnitz

[Gottfried Wilhelm Leibnitz](https://en.wikipedia.org/wiki/Gottfried_Leibniz) wrote "La Monadologie" in 1714. Although Leibnitz was German, he wrote the text in French - the scientific Lingua Franca of his age. Almost 300 years later, he inspired an American  computer scientist named [Jeffrey Snover](https://www.jsnover.com/) with his work.  He wrote the [Monad Manifesto](http://www.jsnover.com/Docs/MonadManifesto.pdf) in 2002. This marked the beginning of the Monad Shell, which would later become PowerShell. It's fair to say, then, that Leibniz is the godfather of PowerShell.

**The Project Gutenberg eBook of La monadologie (1909)**

<img src="https://gutenberg.org/cache/epub/17641/17641-cover.png" alt="https://gutenberg.org/cache/epub/17641/" style="zoom:25%;" />

