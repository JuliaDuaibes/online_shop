import base64
import json
from collections import defaultdict
from typing import Annotated, Optional

from pydantic import BaseModel, ConfigDict, Field, StringConstraints, field_validator, model_validator

from .database import IMAGE_CHUNK_BYTES

MAX_PHOTOS = 8
MAX_COLORS = 12
MAX_SIZES = 24
MAX_IMAGE_BYTES = 5 * 1024 * 1024
MAX_PRODUCT_IMAGE_BYTES = 20 * 1024 * 1024
OptionName = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=64)]


class ProductPhoto(BaseModel):
    model_config = ConfigDict(extra="forbid")

    image_name: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=255)]
    image: str = Field(min_length=4, max_length=4 * ((MAX_IMAGE_BYTES + 2) // 3))

    @field_validator("image")
    @classmethod
    def validate_image(cls, value):
        if not 0 < len(base64.b64decode(value, validate=True)) <= MAX_IMAGE_BYTES:
            raise ValueError("Each photo must be at most 5 MB")
        return value


class ProductColor(BaseModel):
    model_config = ConfigDict(extra="forbid")

    name: OptionName
    ar: Optional[OptionName] = None
    en: Optional[OptionName] = None
    photo: ProductPhoto


class ProductOptions(BaseModel):
    model_config = ConfigDict(extra="forbid")

    gallery: list[ProductPhoto] = Field(default_factory=list, max_length=MAX_PHOTOS)
    colors: list[ProductColor] = Field(default_factory=list, max_length=MAX_COLORS)
    sizes: list[OptionName] = Field(default_factory=list, max_length=MAX_SIZES)

    @model_validator(mode="after")
    def validate_options(self):
        for names in (
            [color.name for color in self.colors],
            [color.ar for color in self.colors if color.ar is not None],
            [color.en for color in self.colors if color.en is not None],
            self.sizes,
        ):
            if len({name.casefold() for name in names}) != len(names):
                raise ValueError("Color and size names must be unique")
        photos = [*self.gallery, *(color.photo for color in self.colors)]
        if sum(len(base64.b64decode(photo.image)) for photo in photos) > MAX_PRODUCT_IMAGE_BYTES:
            raise ValueError("The product photos must total at most 20 MB")
        return self


def read_option_metadata(cursor, product_id):
    cursor.execute("SELECT metadata FROM product_options WHERE product_id=%s", (product_id,))
    row = cursor.fetchone()
    return json.loads(row["metadata"]) if row else {"gallery": [], "colors": [], "sizes": []}


def photo_entries(metadata):
    return [*metadata["gallery"], *(color["photo"] for color in metadata["colors"])]


def read_options(cursor, product_id):
    metadata = read_option_metadata(cursor, product_id)
    photos = photo_entries(metadata)
    if not photos:
        return metadata
    cursor.execute(
        "SELECT slot, data FROM product_option_image_chunks WHERE product_id=%s ORDER BY slot,chunk_index",
        (product_id,),
    )
    chunks = defaultdict(list)
    for row in cursor.fetchall():
        chunks[row["slot"]].append(row["data"])
    for photo in photos:
        photo["image"] = base64.b64encode(b"".join(chunks[photo.pop("slot")])).decode("ascii")
    return metadata


def write_options(cursor, product_id, options):
    metadata = options.model_dump()
    images = []
    for slot, photo in enumerate(photo_entries(metadata)):
        images.append(base64.b64decode(photo.pop("image")))
        photo["slot"] = slot
    cursor.execute("DELETE FROM product_options WHERE product_id=%s", (product_id,))
    if not (images or options.sizes):
        return
    cursor.execute(
        "INSERT INTO product_options (product_id, metadata) VALUES (%s,%s)",
        (product_id, json.dumps(metadata, ensure_ascii=False)),
    )
    for slot, image in enumerate(images):
        for index, offset in enumerate(range(0, len(image), IMAGE_CHUNK_BYTES)):
            cursor.execute(
                "INSERT INTO product_option_image_chunks (product_id,slot,chunk_index,data) VALUES (%s,%s,%s,%s)",
                (product_id, slot, index, image[offset:offset + IMAGE_CHUNK_BYTES]),
            )
