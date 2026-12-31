// Vecteurs générés avec des clés jetables (RSA 1024, e = 17) et le module `pow` de Python.
// Aucune de ces valeurs n'est liée à un compte ou à un serveur réel.
nonisolated enum Vectors {
    static let modulus = [
        "e869e2e7acb75ef2fa845fb7fc29957b57585bbd2bf9566336a22b88ce3133958fc5c72045e68e4b5367b2191d7e05fd",
        "caef9aeb9d64970dc014dee06838045f785abc5ae21d08f0152c32c5b230fcf2b16b8aa9230d765195c0b680f970d625",
        "d03485559b80b86a0d69373983a71e866b0e0fc69fef195f823b7ed8d0c68e97"
    ].joined()
    static let base = [
        "a170b3339263059f28c105d1fb17c2390c192cfd3ac94af0f21ddb66cad4a268d116ece1738f7d93d9c172411e20b8f6",
        "b0d549b6f03675a1600a35a099950d836f675cc81e74ef5e8e25d940ed904759531985d5d9dc9f81818e811892f902bd",
        "23f0824128b2f330c5c7fd0a6a3a4506513270e269e0d37f2a74de452e6b438"
    ].joined()
    static let power = [
        "2098e7249c1e11339b47f050228954cb5d97cb3a635bda33112e1d5719e9693feda70347c6bb13f8ecf34980985206da",
        "6efc020275b483e12d9995605ad40e83a1c74d69d989ec9fed903fa99f964a7be22040a1e0eaf563ba6e57535fa6e99e",
        "09ad91c864076a92d2047e5072341373d42d949251a0bc24f461f2259cfd2da4"
    ].joined()
    /// Module n° 2 chiffré avec la clé privée du n° 1, comme `Kiw` et `ms_key`.
    static let encryptedModulus = [
        "5a8a48a573f46c97b0246b23788b23b848410f5e33f8825e3aadaeb4967cf6dc5d96d08812f4cd3e41f51dace23bf49f",
        "1880887df6b2bedc2c43faa3131017b87e2612e86ed70676fff5fadedc7aefe207cd6b23ad8df658bd8c5653749c04a1",
        "bfc9c2f9fd08abf516d9d0e7c634577ea5ce44c721c396b062ab856334762b4b7033026e9ad60989ca38252830d5a969",
        "782dacf407f8e591ea7b582ab0f7f4d7fd4af6f46b70323cdffc049fa69d2e9238a3f5e8e04600d49fb0c83c45932ead",
        "9ebde1a69b4e9d46fa9e9077f9daed0d24ee8634776c4165e5e0643636409f9334acff49f4783d27eafaeeba26c354d0",
        "4a70a78d977679a5823417e81d13d2e7665280fa80a77d296112698cc24b4cdcfac3e21a06c5caf66b71d7c1b79bbe71",
        "6020bd8ad502a6a09686a334d273a27114158b96748b783d1b1da3bbced97dd1c0eb49f006726986748943497542aef5",
        "dfb535555353041d11df34e2a628cfedc31ef7be402938d189efb5844c1c004d687eeaaf23767c94713a76d75d8205d3"
    ].joined()
    /// Bloc OAEP-SHA256 du message « bonjour InWebo ».
    static let oaepBlock = [
        "00249dd5c9e39c597aced15ac37f9341ae5b0fe5c6c5b6dc21d8ec2386bd6233c12a7d35c4cb50d25387795c9cca4b6c",
        "843537bfd1027cdd40265f415d151ea3bbc987eace98a9986b983b8f39c8c9f1dbf6f64fb729cb144e13d93dba5bbb2c",
        "70491b0a34027f67ad7dd2a6477aec654cee6c6e6b666b66b29b1e5d701a9734"
    ].joined()
}
