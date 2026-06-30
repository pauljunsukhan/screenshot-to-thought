import CryptoKit
import Foundation

public enum SensitiveTitleFilter {
  public static let fallbackTitle = "Sensitive Screenshot"

  private static let flaggedTokenHashes: Set<String> = [
    "6ac3c336e4094835293a3fed8a4b5fedde1b5e2626d9838fed50693bba00af0e",
    "31506a8448a761a448a08aa69d9116ea8a6cb1c6b3f4244b3043051f69c9cc3c",
    "b690cdbe59f14b3be083db03237e04051abd85c4ffe35180723e9cb45cd3a519",
    "bb61ef40814ce34c1edf0edb609854be9793198a8f60b67d9fb26643c32281d3",
    "85fc17f7069acd39a5c636cd0a6530651096128da447959f5e250824857dc559",
    "30a989afc82c0a21139573591de4e5ff37994f7d1506a9acf2b5997005c2649f",
    "d75a838dc758ba17f28bd8dbac605cb70c35465263d5733164521de2f7ef7926",
    "5a9d9dcefb56e593cbb6c58eb83a5a112d277053dacf9ffef31449c48bc578bd",
    "e512a05583448f44790783f986b1f36925c8cfc42338ca0e1caa637755bd15ae",
    "f50c51ed2315dcf3fa88181cf033f8029cac64f7dea4048327ca032ec102ea74",
    "ad505b0be8a49b89273e307106fa42133cbd804456724c5e7635bd953215d92a",
    "796e43a5a8cdb73b92b5f59eb50610cea3efa8ce229cd7f0557983091b2b4552",
    "0f28c4960d96647e77e7ab6d13b85bd16c7ca56f45df802cdc763a5e5c0c7863",
    "566f532d486c947709d3d0e6b7575af8380248db66dada211d58eb00ad585297",
    "c2c3b68b48832afd9a4dbdd474c1b6c81c8baecdb71446f9947dac72dd0fe93d",
    "9ae315a94e428a7ee3b5e48adae6541965d93b86acf10ffa1c45b93b6fe577b4",
    "9915ba2d822280f22c283df4e76584a40e0119fc58f73c5f84d4fdb04d04fa6f",
    "8f5083e3e5c7dc8932f2bf58212f963f3a44752618c96297f82623f736c52738",
    "158869a97379229b7681efae9d7f9c9214134e836d649ba53477c0c111414d59",
    "bd331fb1d24298f52943034a243a341877957b895f4372b11babb87262904ed6",
    "120f6e5b4ea32f65bda68452fcfaaef06b0136e1d0e4a6f60bc3771fa0936dd6",
    "08a841e996781e9e77d30a4e4420a8f501a280b00624e6d1224bf54aaff73eba",
    "f9d0d9b18ae9033a5ea36df19bf279b059e887a9ae785db81117bceaecc95933",
    "98b52c4b6b7d1f48e7477a5ccc10955dd195d0ac5a38c8281bfeb08762634909",
    "c3de533e9b7fe63b79f648687a30d2861edd92fe7c3cd1f2c485e0a605367624",
    "16ea09fc78ca83ca502cbcf2377acdf280bf18f61e259153f0868405eedab5ef",
    "886d51e97ad7931d0d2af8439ca6d9e4887e3c2b469ed247cbd68ceb3649ccde",
    "59cc3cb8a42973019cddacdee59e0aa7746ba6c203af78cefb453cb3a1b6610d",
    "867d78976655050c6f3621a708b12be3eec80af71355b97bae7a6e50e52b3a1d",
    "a76d588d0047e3b043406060ba6170e2313f46f15a084d680464f881f1efeeb9",
    "be2db2bf99f64685e99a8ccfb2edc983b0810a3869f0cb12a410a3d2757d7f66",
    "a6ee0e6b8b6a6ba1287f6d14dd0e97b37db9e1c1be07072c344957af0fa07506",
    "0632813d1fd36b45a9ccdbdb5e04ae088b14c07548f460a3fb9345162f7d94c9",
    "d7d34a40733b781818e489f6724cae6cf19170d051b4f94372efb304256daded",
  ]

  public static func sanitizedTitle(_ title: String, context: String = "") -> String {
    guard !containsFlaggedToken(in: "\(title) \(context)") else {
      return fallbackTitle
    }
    return title
  }

  static func containsFlaggedToken(in text: String, flaggedHashes: Set<String> = flaggedTokenHashes) -> Bool {
    tokens(in: text).contains { flaggedHashes.contains(hash($0)) }
  }

  static func hash(_ token: String) -> String {
    SHA256.hash(data: Data(token.utf8)).map { String(format: "%02x", $0) }.joined()
  }

  private static func tokens(in text: String) -> [String] {
    var tokens: [String] = []
    var current = ""
    for scalar in text.unicodeScalars {
      if CharacterSet.alphanumerics.contains(scalar) {
        current.unicodeScalars.append(scalar)
      } else if !current.isEmpty {
        tokens.append(current.lowercased())
        current.removeAll(keepingCapacity: true)
      }
    }
    if !current.isEmpty {
      tokens.append(current.lowercased())
    }
    return tokens
  }
}
