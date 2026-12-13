module SimilarBooks exposing (Res, SimilarUser, decodeRes, decodeSimilarUser, encodeRes, encodeSimilarUser)

import Book exposing (Book)
import Json.Decode
import Json.Encode
import Serializer.Json.Extra


type alias Res =
    { similarUsers : List SimilarUser
    , mostCommonBooks : List Book
    }


type alias SimilarUser =
    { userId : Int, books : List Book, inCommon : Int }


decodeRes : Json.Decode.Decoder Res
decodeRes =
    Json.Decode.succeed Res
        |> Serializer.Json.Extra.andMap (Json.Decode.field "similarUsers" (Json.Decode.list decodeSimilarUser))
        |> Serializer.Json.Extra.andMap (Json.Decode.field "mostCommonBooks" (Json.Decode.list Book.decodeBook))


decodeSimilarUser : Json.Decode.Decoder SimilarUser
decodeSimilarUser =
    Json.Decode.succeed SimilarUser
        |> Serializer.Json.Extra.andMap (Json.Decode.field "userId" Json.Decode.int)
        |> Serializer.Json.Extra.andMap (Json.Decode.field "books" (Json.Decode.list Book.apiDecoder))
        |> Serializer.Json.Extra.andMap (Json.Decode.field "inCommon" Json.Decode.int)


encodeRes : Res -> Json.Encode.Value
encodeRes record =
    Json.Encode.object
        [ ( "similarUsers", Json.Encode.list encodeSimilarUser record.similarUsers )
        , ( "mostCommonBooks", Json.Encode.list Book.encodeBook record.mostCommonBooks )
        ]


encodeSimilarUser : SimilarUser -> Json.Encode.Value
encodeSimilarUser record =
    Json.Encode.object
        [ ( "userId", Json.Encode.int record.userId )
        , ( "books", Json.Encode.list Book.encodeBook record.books )
        , ( "inCommon", Json.Encode.int record.inCommon )
        ]
