module Book exposing (Book, apiDecoder, decodeBook, encodeBook)

import Json.Decode
import Json.Encode
import Serializer.Json.Extra


type alias Book =
    { id : Int, author : String, title : String, popularity : Int }


apiDecoder : Json.Decode.Decoder Book
apiDecoder =
    Json.Decode.map4 Book
        (Json.Decode.index 0 Json.Decode.int)
        (Json.Decode.index 1 Json.Decode.string)
        (Json.Decode.index 2 Json.Decode.string)
        (Json.Decode.index 3 Json.Decode.int)


decodeBook : Json.Decode.Decoder Book
decodeBook =
    Json.Decode.succeed Book
        |> Serializer.Json.Extra.andMap (Json.Decode.field "id" Json.Decode.int)
        |> Serializer.Json.Extra.andMap (Json.Decode.field "author" Json.Decode.string)
        |> Serializer.Json.Extra.andMap (Json.Decode.field "title" Json.Decode.string)
        |> Serializer.Json.Extra.andMap (Json.Decode.field "popularity" Json.Decode.int)


encodeBook : Book -> Json.Encode.Value
encodeBook record =
    Json.Encode.object
        [ ( "id", Json.Encode.int record.id )
        , ( "author", Json.Encode.string record.author )
        , ( "title", Json.Encode.string record.title )
        , ( "popularity", Json.Encode.int record.popularity )
        ]
